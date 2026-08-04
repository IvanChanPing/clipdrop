// OShareContentArea.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1b share_content)
//
// WHAT: the fixed-height 222pt content region of the O+ share panel that shows exactly ONE of the three
// mutually exclusive states — searching / device list / sharing off — switching with a tween (NO
// physics bounce). Renders from OSharePanelState. WHERE: middle of OShareSharePanel.
// LAYOUT: searching + sharing-off are centred in the frame; the device list is TOP-aligned (Android
// FrameLayout default, per review). FLAGGED STAND-IN: the 0.25s cross-state tween duration has no O+
// token (COUI internal). STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareContentArea: View {
    public let state: OSharePanelState
    public let onTurnOnSharing: () -> Void

    public init(state: OSharePanelState, onTurnOnSharing: @escaping () -> Void = {}) {
        self.state = state; self.onTurnOnSharing = onTurnOnSharing
    }

    public var body: some View {
        Group {
            switch state {
            case .searching:
                OShareSearchingView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)          // centred art + label
            case .deviceList(let my, let other):
                OShareDeviceListView(myDevices: my, otherDevices: other)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)  // top-aligned
            case .sharingOff:
                OShareSharingOffView(onTurnOnSharing: onTurnOnSharing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)          // centred icon + button
            }
        }
        .frame(height: OShareDim.shareContentHeight)                            // 222pt fixed
        // tween-only state switch (project rule: no physics bounce). Duration is a flagged stand-in.
        .animation(.easeInOut(duration: 0.25), value: state)
    }
}

struct OShareContentArea_Previews: PreviewProvider {
    static var previews: some View {
        let tiles = [OShareDeviceTileState(id: "1", name: "Pixel 8", glyphAsset: "icon_mobile",
                                           transfer: .receiving(percent: 42))]
        return Group {
            OShareContentArea(state: .searching)
            OShareContentArea(state: .deviceList(my: tiles, other: []))
            OShareContentArea(state: .sharingOff)
        }
        .previewLayout(.sizeThatFits)
    }
}

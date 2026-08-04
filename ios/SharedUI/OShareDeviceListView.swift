// OShareDeviceListView.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1b layout_device)
//
// WHAT: the O+ share-panel device-list state — a "My device" section and an "Other devices" section,
// each a labelled horizontal row of OShareDeviceTile. Renders from OSharePanelState.deviceList(my:other:).
// WHERE: OShareContentArea's `.deviceList` case. WHY: exact O+ populated state.
// FLAGGED STAND-INS (not silently invented): the section-label uses tips 12sp because
// couiTextAppearanceSmallButton's size (UX_SOURCE §1b) was not extracted; inter-tile spacing uses the
// SwiftUI default (O+ has no extracted gap token). STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareDeviceListView: View {
    public let myDevices: [OShareDeviceTileState]
    public let otherDevices: [OShareDeviceTileState]

    public init(myDevices: [OShareDeviceTileState], otherDevices: [OShareDeviceTileState]) {
        self.myDevices = myDevices; self.otherDevices = otherDevices
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !myDevices.isEmpty {
                sectionLabel(OShareStrings.myDevice)                       // "My device"
                deviceRow(myDevices)
                    .padding(.bottom, OShareDim.shareRecentMarginBottom)   // 24pt under the "My device" block
            }
            if !otherDevices.isEmpty {
                sectionLabel(OShareStrings.otherDevices)                   // "Other devices"
                deviceRow(otherDevices)
            }
        }
    }

    // sectionLabel — small section header, shareTitle colour, 30pt leading margin (share_margin_left).
    // Font is a flagged stand-in (see header).
    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(OShareFont.tips)
            .foregroundColor(OShareColor.shareTitle)
            .padding(.leading, OShareDim.shareMarginLeft)
    }

    // deviceRow — horizontal row of device tiles, 16pt side margins (share_device_list_margin),
    // 8pt (share_list_margin_title) below the section label. NOTE: 16pt applied as content inset
    // inside the ScrollView (tiles scroll to the screen edge), a deliberate divergence from Android's
    // viewport margin.
    private func deviceRow(_ devices: [OShareDeviceTileState]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(devices) { d in
                    OShareDeviceTile(name: d.name,
                                     status: d.transfer.statusText,
                                     progress: d.transfer.ringProgress,
                                     showSuccess: d.transfer.showsSuccess,
                                     glyphAsset: d.glyphAsset,
                                     subscriptAsset: d.subscriptAsset)
                }
            }
            .padding(.horizontal, OShareDim.shareDeviceListMargin)
        }
        .padding(.top, OShareDim.shareListMarginTitle)
    }
}

struct OShareDeviceListView_Previews: PreviewProvider {
    static var previews: some View {
        let mine = [OShareDeviceTileState(id: "m1", name: "Pixel 8", glyphAsset: "icon_mobile",
                                          transfer: .receiving(percent: 42))]
        let others = [OShareDeviceTileState(id: "o1", name: "MacBook", glyphAsset: "icon_macbook"),
                      OShareDeviceTileState(id: "o2", name: "iPad", glyphAsset: "icon_pad",
                                            transfer: .done)]
        return Group {
            OShareDeviceListView(myDevices: mine, otherDevices: others).preferredColorScheme(.light)
            OShareDeviceListView(myDevices: mine, otherDevices: others).preferredColorScheme(.dark)
        }
        .previewLayout(.sizeThatFits)
    }
}

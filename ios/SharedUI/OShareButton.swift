// OShareButton.swift — ClipDrop SharedUI (docs/UX_SOURCE.md §1b · COUI couiButtonColorfulDefaultStyle)
//
// WHAT: the O+ Connect button — the real COUI "colorful" capsule (couiButtonColorfulDefaultStyle →
// Widget.COUI.Button.Large), NOT a default SwiftUI system button. Two kinds: `.colorful` (primary-blue
// filled capsule, white 16sp label) and `.plain` (borderless label-primary black/white text, for
// secondary actions like Decline/Cancel — Widget.COUI.Button.Large.Borderless). WHY: so every ClipDrop button matches the extracted O+/iOS aesthetic
// instead of the generic `.borderedProminent` system look. Every value is a decompiled token
// (buttonHeight 44, buttonRadius 21.5 = pill, buttonHPadding 12, primary #006aff/#1875f5, onPrimary
// white, OShareFont.button 16sp). Disabled dims the LABEL to 54% (coui_btn_default_text_disabled_color)
// while keeping the fill, per COUI; the .plain (borderless) label uses couiColorLabelPrimary enabled and
// couiBtnSecondaryTextColorDisable when disabled. FLAGGED STAND-IN: the pressed dim 0.6 (exact COUI
// pressed alpha not extracted). Pass width OR fillWidth, not both. STATUS: compile-only; parity UNVERIFIED.
import SwiftUI

public struct OShareButton: View {
    public enum Kind { case colorful, plain, gray }

    public let title: String
    public let kind: Kind
    /// Fixed width (e.g. help_button_width 220 for "Turn on sharing"); nil = intrinsic / fillWidth.
    public let width: CGFloat?
    public let fillWidth: Bool
    public let isEnabled: Bool
    public let action: () -> Void

    public init(_ title: String,
                kind: Kind = .colorful,
                width: CGFloat? = nil,
                fillWidth: Bool = false,
                isEnabled: Bool = true,
                action: @escaping () -> Void) {
        self.title = title; self.kind = kind; self.width = width
        self.fillWidth = fillWidth; self.isEnabled = isEnabled; self.action = action
    }

    // labelColor — colorful: white, dimmed to 54% disabled (coui_btn_default_text_disabled). plain
    // (borderless): couiColorLabelPrimary enabled / couiBtnSecondaryTextColorDisable disabled.
    private var labelColor: Color {
        switch kind {
        case .colorful: return OShareColor.onPrimary.opacity(isEnabled ? 1 : 0.54)
        case .plain:    return isEnabled ? OShareColor.labelPrimary : OShareColor.labelPrimaryDisabled
        case .gray:     return isEnabled ? OShareColor.labelPrimary : OShareColor.labelPrimaryDisabled
        }
    }

    public var body: some View {
        Button(action: action) {
            // buttonLabel — 16sp medium; white on the colorful fill, label-primary (black/white) when plain.
            Text(title)
                .font(OShareFont.button)
                .foregroundColor(labelColor)
                .padding(.horizontal, OShareDim.buttonHPadding)
                .frame(width: width, height: OShareDim.buttonHeight)
                .frame(maxWidth: fillWidth ? .infinity : nil)
                .background(colorfulFill)                       // colorful = pill fill; plain = nothing
                .contentShape(Rectangle())
        }
        .buttonStyle(OShareButtonPressStyle())                 // COUI-style press dim (see PressStyle)
        .disabled(!isEnabled)
    }

    // buttonFill — colorful: 21.5pt pill in O+ primary blue; gray: same pill in buttonGray (COINED,
    // for the Receive button); plain: no fill (borderless).
    @ViewBuilder private var colorfulFill: some View {
        switch kind {
        case .colorful:
            RoundedRectangle(cornerRadius: OShareDim.buttonRadius, style: .circular).fill(OShareColor.primary)
        case .gray:
            RoundedRectangle(cornerRadius: OShareDim.buttonRadius, style: .circular).fill(OShareColor.buttonGray)
        case .plain:
            EmptyView()
        }
    }
}

/// COUI-style press feedback: the button dims while pressed (COUI buttons dim on touch). The exact
/// COUI pressed alpha is unextracted — 0.6 is a flagged stand-in (still far better than a dead button).
struct OShareButtonPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct OShareButton_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 12) {
            OShareButton(OShareStrings.startSending, fillWidth: true, action: {})
            OShareButton(OShareStrings.turnOnSharing, width: OShareDim.helpButtonWidth, action: {})
            OShareButton(OShareStrings.startSending, isEnabled: false, action: {})
            OShareButton(OShareStrings.receiveCancel, kind: .plain, action: {})
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}

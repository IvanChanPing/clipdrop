// OSharePanelSheet.swift — ClipDrop SharedUI (design-review 3a/3b · COUI bottom sheet)
//
// WHAT: the COUI bottom-sheet SURFACE that O+'s share.xml assumes it lives inside. O+'s share.xml root is
// transparent because on Android the panel is hosted in a COUI bottom-sheet dialog that supplies the
// surface, top corner radius, and scrim. This container reproduces that: it pins its content to the
// BOTTOM of the screen on a rounded-top surface (16pt = coui_bottom_sheet_bg_top_corner_radius,
// dimens.xml:291) filled with the coui popup-list background (OShareColor.titleBarBackground). WHY:
// without it the panel is a floating strip over a void (design-review 3a) and the send screen has a
// large empty gap (3b). WHERE: wraps OShareSharePanel + the clip-specific controls in the send/receive
// screens. STATUS: compile-only (macOS CI is the gate). The scrim colour + dialog elevation are COUI
// values not yet extracted — no scrim/shadow is rendered (flagged) rather than inventing one.
import SwiftUI
import UIKit

public struct OSharePanelSheet<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)                         // push the sheet to the bottom of the screen
            // sheetSurface — the panel content on a rounded-top (16pt) coui popup surface.
            VStack(spacing: 0) { content }
                .frame(maxWidth: .infinity)
                .background(
                    OShareColor.titleBarBackground
                        .clipShape(OShareTopRoundedCorners(radius: 16))
                )
        }
        .ignoresSafeArea(edges: .bottom)                 // surface runs to the bottom edge
    }
}

/// Rounds only the TOP two corners (coui_bottom_sheet_bg_top_corner_radius 16dp).
struct OShareTopRoundedCorners: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect,
                          byRoundingCorners: [.topLeft, .topRight],
                          cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

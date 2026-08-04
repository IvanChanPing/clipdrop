// OShareDeviceTile.swift — ClipDrop SharedUI (ROADMAP step 9; docs/UX_SOURCE.md §2)
//
// WHAT: the O+ Connect device tile — the core visual of the share panel: a circular avatar ringed
// by a COUICircleProgressBar, with a name label and a per-device status line under it. Pulled from
// res/layout/device_adapter.xml (docs/UX_SOURCE.md §2); every dimension/colour/font comes from
// OShareTokens (no invented values). In ClipDrop the tile represents the ANDROID receiver, and the
// status line is driven by the O+ transfer state machine (OShareStrings: Pending → Connecting… →
// "%1$s received" → Canceled/Disconnected).
//
// UI ELEMENTS (labelled by look, per the document-every-change rule):
//   • deviceProgressRing  — 62pt circular ring around the avatar; grey track + accent arc = progress.
//   • deviceAvatarPlate   — round tinted plate + device glyph centred inside the ring.
//   • deviceSuccessBadge  — 20pt send-complete Lottie overlaid on the avatar when a run completes.
//   • deviceSubscriptBadge— optional 20pt badge orbiting the avatar at 135°, radius 28pt.
//   • deviceNameLabel     — 10sp single-line name (maxWidth 70pt) below the avatar.
//   • deviceStatusLabel   — 10sp single-line status line below the name.
//
// STATUS: compile-only (no Mac here; macOS CI is the compile gate). Visual parity is
// simulator/device-gated. Plate + glyph are the REAL O+ drawables from Assets.xcassets
// (oshare_icon_default_bg + icon_mobile/pad/macbook/imac/oshare_icon_default). Two values remain
// stand-ins, flagged (not silently invented): the ring stroke width (3pt, a COUI internal absent
// from dimens.xml) and the progress-arc colour (system accent standing in for O+'s
// `?couiColorContainerTheme`, a theme attribute with no static resource in the decompile).

import SwiftUI
import Foundation   // cos/sin for the subscript-badge offset (explicit, not a SwiftUI re-export)

/// One device in the O+ share panel. `progress` is 0…1 (bytes sent / total); `showSuccess` overlays
/// the send-complete animation; `status` is an OShareStrings state string.
public struct OShareDeviceTile: View {
    public let name: String
    public let status: String
    public let progress: Double
    public let showSuccess: Bool
    /// Asset-catalog name of the O+ device glyph (icon_mobile / icon_pad / icon_macbook / icon_imac /
    /// oshare_icon_default) — all real O+ drawables in Assets.xcassets, rendered over the
    /// oshare_icon_default_bg plate. Matches OShareDeviceTileState.glyphAsset 1:1 (no mapping seam).
    public let glyphAsset: String
    /// Optional 20pt subscript badge asset orbiting the avatar at 135°/28pt (feeds from
    /// OShareDeviceTileState.subscriptAsset). nil in practice until the O+ badge drawable is
    /// extracted (GAP-5); the param exists so the list view can pass the state field through.
    public let subscriptAsset: String?

    public init(name: String,
                status: String,
                progress: Double = 0,
                showSuccess: Bool = false,
                glyphAsset: String = "oshare_icon_default",
                subscriptAsset: String? = nil) {
        self.name = name
        self.status = status
        self.progress = min(max(progress, 0), 1)
        self.showSuccess = showSuccess
        self.glyphAsset = glyphAsset
        self.subscriptAsset = subscriptAsset
    }

    private let ringStrokeWidth: CGFloat = 3   // COUI internal; not in decompiled dimens (see header)

    public var body: some View {
        VStack(spacing: 0) {
            avatarWithRing
            // deviceNameLabel — 10sp, single line, capped at 70pt, 2pt below the avatar.
            Text(name)
                .font(OShareFont.status)
                .foregroundColor(OShareColor.deviceLabelText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: OShareDim.deviceNameMaxWidth)
                .padding(.top, OShareDim.deviceNameMarginTop)
            // deviceStatusLabel — 10sp, single line, capped at 70pt, 10pt bottom margin.
            Text(status)
                .font(OShareFont.status)
                .foregroundColor(OShareColor.deviceLabelText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: OShareDim.deviceNameMaxWidth)
                .padding(.bottom, OShareDim.statusMarginBottom)
        }
    }

    private var avatarWithRing: some View {
        ZStack {
            // deviceAvatarPlate — real O+ plate drawable (oshare_icon_default_bg), 64pt = deviceIconWidth.
            Image("oshare_icon_default_bg")
                .resizable().scaledToFit()
                .frame(width: OShareDim.deviceIconWidth - 2 * OShareDim.deviceIconPadding,
                       height: OShareDim.deviceIconWidth - 2 * OShareDim.deviceIconPadding)
            // deviceAvatarGlyph — the O+ device icon, sized deviceIconWidth − 2×deviceIconPadding = 52pt.
            Image(glyphAsset)
                .resizable().scaledToFit()
                .frame(width: OShareDim.deviceIconWidth - 2 * OShareDim.deviceIconPadding,
                       height: OShareDim.deviceIconWidth - 2 * OShareDim.deviceIconPadding)

            // deviceProgressRing (track) — grey circle at 62pt (progressCircleWidth), drawn OVER the
            // plate so the ring stays visible around the avatar. backgroundProgress #2c000000.
            Circle()
                .stroke(OShareColor.backgroundProgress, lineWidth: ringStrokeWidth)
                .frame(width: OShareDim.progressCircleWidth, height: OShareDim.progressCircleWidth)
            // deviceProgressRing (progress arc) — accent arc from 12 o'clock, clockwise.
            Circle()
                .trim(from: 0, to: progress)
                .stroke(OShareColor.primary,
                        style: StrokeStyle(lineWidth: ringStrokeWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: OShareDim.progressCircleWidth, height: OShareDim.progressCircleWidth)

            // deviceSubscriptBadge — optional 20pt badge orbiting the avatar at 135° clockwise from
            // 12 o'clock, radius 28pt (device_adapter.xml layout_constraintCircleAngle=135 +
            // device_subscript_radius). ConstraintLayout angle is clockwise-from-top: x=r·sin, y=-r·cos.
            // The badge drawable itself is still GAP-5, so nil in practice.
            if let subscriptAsset {
                Image(subscriptAsset)
                    .resizable().scaledToFit()
                    .frame(width: OShareDim.deviceIconAnimWidth, height: OShareDim.deviceIconAnimWidth)
                    .offset(x: OShareDim.deviceSubscriptRadius * CGFloat(sin(OShareDim.deviceSubscriptAngleDegrees * .pi / 180)),
                            y: -OShareDim.deviceSubscriptRadius * CGFloat(cos(OShareDim.deviceSubscriptAngleDegrees * .pi / 180)))
            }
            // deviceSuccessBadge — 20pt send-complete Lottie, CENTRED over the avatar (device_adapter.xml:
            // anim_send_complete is a child of the avatar FrameLayout with margin 20 ≈ centred for a 20pt view).
            if showSuccess {
                OShareLottieView(name: OShareLottieView.sendCompleteForIOS, loopMode: .playOnce)
                    .frame(width: OShareDim.deviceIconAnimWidth, height: OShareDim.deviceIconAnimWidth)
            }
        }
        // Reserve the 64pt avatar footprint so tile layout is stable regardless of ring/plate size.
        .frame(width: OShareDim.deviceIconWidth, height: OShareDim.deviceIconWidth)
    }
}

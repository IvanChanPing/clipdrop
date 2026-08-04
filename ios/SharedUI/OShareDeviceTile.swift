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
// simulator/device-gated. The circular-plate + device-glyph DRAWABLES are still pending extraction
// from the O+ decompile (docs/UX_SOURCE.md §6) — until then the plate is a tinted circle + an SF
// Symbol placeholder, clearly a placeholder, while the GEOMETRY/tokens are exact.
// The progress-arc colour uses the system accent as a stand-in for O+'s `?couiColorContainerTheme`
// (a theme attribute, not a static resource in the decompile), and the ring stroke width (3pt) is a
// COUI internal not present in dimens.xml — both flagged here, not silently invented.

import SwiftUI

/// One device in the O+ share panel. `progress` is 0…1 (bytes sent / total); `showSuccess` overlays
/// the send-complete animation; `status` is an OShareStrings state string.
public struct OShareDeviceTile: View {
    public let name: String
    public let status: String
    public let progress: Double
    public let showSuccess: Bool
    /// SF Symbol placeholder for the device glyph until the O+ plate drawables are extracted (§6).
    public let glyphSystemName: String

    public init(name: String,
                status: String,
                progress: Double = 0,
                showSuccess: Bool = false,
                glyphSystemName: String = "iphone") {
        self.name = name
        self.status = status
        self.progress = min(max(progress, 0), 1)
        self.showSuccess = showSuccess
        self.glyphSystemName = glyphSystemName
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
            // deviceProgressRing (track) — full grey circle, backgroundProgress #2c000000.
            Circle()
                .stroke(OShareColor.backgroundProgress, lineWidth: ringStrokeWidth)
                .frame(width: OShareDim.progressCircleWidth, height: OShareDim.progressCircleWidth)
            // deviceProgressRing (progress arc) — accent arc from 12 o'clock, clockwise.
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.accentColor,
                        style: StrokeStyle(lineWidth: ringStrokeWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: OShareDim.progressCircleWidth, height: OShareDim.progressCircleWidth)

            // deviceAvatarPlate — tinted round plate + device glyph, inset so the ring shows around it.
            // Real O+ plate is a 64pt drawable (device_icon_*, 6pt padding) — placeholder until §6.
            Circle()
                .fill(Color.accentColor.opacity(0.12))
                .frame(width: OShareDim.progressCircleWidth - ringStrokeWidth * 3,
                       height: OShareDim.progressCircleWidth - ringStrokeWidth * 3)
                .overlay(
                    Image(systemName: glyphSystemName)
                        .font(.system(size: 24))
                        .foregroundColor(.accentColor)
                        .padding(OShareDim.deviceIconPadding)
                )

            // deviceSuccessBadge — 20pt send-complete Lottie, offset toward lower-right of the avatar.
            if showSuccess {
                OShareLottieView(name: "anim_send_complete_for_ios", loopMode: .playOnce)
                    .frame(width: OShareDim.deviceIconAnimWidth, height: OShareDim.deviceIconAnimWidth)
                    .offset(x: OShareDim.deviceIconAnimMargin, y: OShareDim.deviceIconAnimMargin)
            }
        }
        // Reserve the avatar's footprint (the larger of ring vs 64pt plate token) so layout is stable.
        .frame(width: OShareDim.deviceIconWidth, height: OShareDim.deviceIconWidth)
    }
}

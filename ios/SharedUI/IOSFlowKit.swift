// IOSFlowKit.swift — ClipDrop SharedUI (approved iOS-style design, docs/design/ios-flows/DESIGN_FLOWS.md)
//
// WHAT: the small set of building blocks every restyled screen uses, drawn to match the approved
// mockups (option C "glass hero" + the dark Live-Activity-style receive banner):
//   - FlowBackground      — soft blue glow at the top fading to the system background (full screen).
//   - FlowStatusPill      — frosted capsule at the top: green dot "Connected to Pixel 8" / grey dot "Not connected".
//   - FlowHalo            — 170pt pale-blue disc with a white (or blue/green/grey) centre circle; optional
//                           blue progress ring drawn around the centre (the "ring fills" on send/receive).
//   - FlowThumbStrip      — row of up to 3 rounded 96pt photo thumbnails ABOVE the halo (user steer
//                           2026-12-08: "put the thumbnails above the circle"); empty slots are grey.
//   - FlowCapsuleButton   — 56pt full-width capsule: blue filled (primary), white frosted with blue text
//                           (secondary) or white frosted with red text (destructive / Cancel).
//   - FlowBanner          — dark rounded card at the top (app tile, title, subtitle, trailing accessory,
//                           optional two pills) — the approved receive offer / progress / complete banner.
//   - FlowThumbnail       — downsamples an image (Data or file URL) to a small UIImage with ImageIO, so a
//                           thumbnail never decodes a full-size photo into memory.
// WHY: one place for the look, so the clip and the full app draw identical screens.
// ANIMATION: no physics springs anywhere (user rule) — only easeInOut / easeOut tweens.
// STATUS: compile-only until macOS CI; visuals checked through ScreenshotTests + Simulator UI test shots.
import SwiftUI
import UIKit
import ImageIO

/// flowBackground — full-screen soft blue glow at the top over the system background.
struct FlowBackground: View {
    var body: some View {
        ZStack {
            Color(UIColor.systemBackground)
            RadialGradient(colors: [Color.blue.opacity(0.20), Color.blue.opacity(0.05), .clear],
                           center: .top, startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// statusPill — frosted capsule; green dot when connected, grey dot otherwise.
struct FlowStatusPill: View {
    let text: String
    var connected: Bool = true
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(connected ? Color.green : Color(UIColor.systemGray3)).frame(width: 9, height: 9)
            Text(text).font(.system(size: 15, weight: .semibold)).lineLimit(1)
        }
        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 14)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().stroke(Color.white.opacity(0.6), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.08), radius: 9, y: 4)
        .accessibilityElement(children: .combine)
    }
}

/// What sits in the middle of the halo.
enum FlowHaloCenter: Equatable {
    case upload        // blue filled centre with an up arrow (Ready to Send)
    case phone         // white centre with a phone glyph (sending / receiving)
    case success       // green filled centre with a white check
    case failed(String) // grey outlined centre with an SF Symbol ("xmark" / "exclamationmark")
}

/// halo — pale-blue disc, centre circle, optional blue progress ring (0…1) around the centre.
struct FlowHalo: View {
    let center: FlowHaloCenter
    var progress: Double? = nil
    var body: some View {
        ZStack {
            Circle().fill(Color.blue.opacity(0.14)).frame(width: 170, height: 170)
            if let progress {
                Circle().stroke(Color.blue.opacity(0.15), lineWidth: 7).frame(width: 128, height: 128)
                Circle().trim(from: 0, to: max(0.001, min(progress, 1)))
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 128, height: 128)
                    .animation(.easeInOut(duration: 0.3), value: progress)
            }
            centre
        }
        .frame(width: 170, height: 170)
    }

    @ViewBuilder private var centre: some View {
        switch center {
        case .upload:
            Circle().fill(Color.blue).frame(width: 104, height: 104)
                .overlay(Image(systemName: "arrow.up").font(.system(size: 40, weight: .semibold)).foregroundColor(.white))
                .shadow(color: Color.blue.opacity(0.3), radius: 10, y: 4)
        case .phone:
            Circle().fill(Color(UIColor.secondarySystemBackground)).frame(width: 104, height: 104)
                .overlay(Image(systemName: "iphone").font(.system(size: 42, weight: .regular)).foregroundColor(.primary))
                .shadow(color: .black.opacity(0.10), radius: 8, y: 4)
        case .success:
            Circle().fill(Color.green).frame(width: 104, height: 104)
                .overlay(Image(systemName: "checkmark").font(.system(size: 44, weight: .bold)).foregroundColor(.white))
        case .failed(let symbol):
            Circle().stroke(Color(UIColor.systemGray), lineWidth: 5).frame(width: 104, height: 104)
                .overlay(Image(systemName: symbol).font(.system(size: 42, weight: .semibold))
                            .foregroundColor(Color(UIColor.systemGray)))
        }
    }
}

/// thumbStrip — up to 3 rounded 96pt thumbnails in a row; slots without an image stay plain grey.
struct FlowThumbStrip: View {
    let images: [UIImage]
    let slots: Int
    var dimmed: Bool = false
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<max(0, min(slots, 3)), id: \.self) { i in
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(UIColor.systemGray5))
                    if i < images.count {
                        Image(uiImage: images[i]).resizable().scaledToFill()
                    }
                }
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(dimmed ? 0.45 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// capsuleButton — 56pt capsule. primary = blue fill; secondary = frosted + blue text; destructive = frosted + red.
struct FlowCapsuleButton: View {
    enum Style { case primary, secondary, destructive }
    let title: String
    var systemImage: String? = nil
    var style: Style = .primary
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(textColor)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(background)
            .shadow(color: style == .primary ? Color.blue.opacity(0.30) : .black.opacity(0.08), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }

    private var textColor: Color {
        switch style {
        case .primary: return .white
        case .secondary: return .blue
        case .destructive: return .red
        }
    }

    @ViewBuilder private var background: some View {
        if style == .primary {
            Capsule().fill(Color.blue)
        } else {
            Capsule().fill(.ultraThinMaterial).overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 0.5))
        }
    }
}

/// banner — dark rounded card at the top: blue app tile, title + subtitle, trailing accessory, optional pills.
struct FlowBanner<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing
    var leftPill: (title: String, action: () -> Void)? = nil
    var rightPill: (title: String, action: () -> Void)? = nil

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 11) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.23, green: 0.63, blue: 1), Color(red: 0.04, green: 0.42, blue: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 40, height: 40)
                    .overlay(Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 17, weight: .semibold)).foregroundColor(.white))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                    Text(subtitle).font(.system(size: 14)).foregroundColor(Color.white.opacity(0.6)).lineLimit(2)
                }
                Spacer(minLength: 6)
                trailing()
            }
            if leftPill != nil || rightPill != nil {
                HStack(spacing: 10) {
                    if let l = leftPill { pill(l.title, fill: Color.white.opacity(0.18), action: l.action) }
                    if let r = rightPill { pill(r.title, fill: Color.blue, action: r.action) }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color(white: 0.11).opacity(0.94)))
        .shadow(color: .black.opacity(0.25), radius: 15, y: 8)
        .padding(.horizontal, 10)
    }

    private func pill(_ title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(fill))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("flowPill.\(title)")
    }
}

/// smallRing — the banner's trailing progress ring (blue arc on a faint track), optional stop square inside.
struct FlowSmallRing: View {
    let progress: Double
    var showsStop: Bool = true
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.2), lineWidth: 4)
            Circle().trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(Color(red: 0.04, green: 0.52, blue: 1), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if showsStop {
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.04, green: 0.52, blue: 1)).frame(width: 10, height: 10)
            }
        }
        .frame(width: 34, height: 34)
    }
}

/// Small thumbnails via ImageIO (never decodes the full image). Returns nil for non-images.
enum FlowThumbnail {
    static let maxPixel = 300

    static func make(from data: Data) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return make(src)
    }

    static func make(fileURL: URL) -> UIImage? {
        guard let src = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return nil }
        return make(src)
    }

    private static func make(_ src: CGImageSource) -> UIImage? {
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// bannerMotion — how the dark banner comes and goes, matched to iOS's own banner feel (user 2026-12-09:
/// "banner must animate like iOS native"). Research (WWDC23 "Animate with springs", transcript read
/// 2026-12-09): iOS motion is tuned as ~0.5 s with a small ~15% bounce ("doesn't feel very bouncy yet,
/// but the long tail feels a little more brisk"); Apple publishes no exact banner values. The user forbids
/// physics springs, so this is a FIXED-TIME curve with a slight overshoot (control point y > 1):
///   in  — drops from above the screen edge, grows from 92% to full size, fades in; 0.5 s, overshoot curve.
///   out — slides back up and fades; 0.25 s ease-in (system banners leave quicker than they arrive).
enum FlowMotion {
    static let bannerIn = Animation.timingCurve(0.22, 1.12, 0.36, 1.0, duration: 0.5)
    static let bannerOut = Animation.easeIn(duration: 0.25)
    static let bannerTransition = AnyTransition.asymmetric(
        insertion: AnyTransition.move(edge: .top)
            .combined(with: .scale(scale: 0.92, anchor: .top))
            .combined(with: .opacity)
            .animation(bannerIn),
        removal: AnyTransition.move(edge: .top)
            .combined(with: .opacity)
            .animation(bannerOut))
}

/// flowItemKind — what a batch is, so the count label says what was really sent (user 2026-12-09: the
/// receive banner said "3 photos received" when one of the 3 was a .bin — "make it match").
/// Rule: photos only when EVERY item is an image, videos only when every item is a video, else files.
/// Sources: O+ Connect ConfirmSeedlingCard.n0 uses receive_success_picture_count only when the batch type
/// contains "image", else receive_success_file_count; AOSP MediaProvider strings have separate photo / video
/// wording and a generic fallback. "photos" (not O+'s "images") is the approved iOS design word.
public enum FlowItemKind: String, Equatable {
    case photos, videos, files

    /// From MIME types ("image/jpeg", "video/mp4", …). Empty list or any other / empty type -> files.
    static func of(mimes: [String]) -> FlowItemKind {
        let m = mimes.map { $0.lowercased() }
        if !m.isEmpty && m.allSatisfy({ $0.hasPrefix("image/") }) { return .photos }
        if !m.isEmpty && m.allSatisfy({ $0.hasPrefix("video/") }) { return .videos }
        return .files
    }
}

/// Plural helper: "1 photo" / "3 photos", "1 video" / "2 videos", "1 file" / "3 files".
func flowItemCount(_ n: Int, _ kind: FlowItemKind) -> String {
    let one: String
    switch kind {
    case .photos: one = "photo"
    case .videos: one = "video"
    case .files: one = "file"
    }
    return "\(n) \(one)\(n == 1 ? "" : "s")"
}

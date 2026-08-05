// OSharePeerLinkView.swift — ClipDrop SharedUI (O+ Connect "waiting to accept" / "connecting" pair)
//
// WHAT: the two hand-off screens between picking a recipient and the progress ring, rebuilt from the
// REAL O+ Connect iOS web UI (user screenshots 2026-08-05): the two devices side by side — this iPhone
// (grey circle) on the LEFT, the recipient (tinted circle) on the RIGHT — with three dots, a LINK
// (chain) icon, three dots between them, each device's name captioned beneath. Below: a bold headline
// + grey subtitle:
//   • waiting  → "Waiting for the recipient to accept" / "Stay on this page."
//   • connecting → "Connecting…" / "You are connecting to the other party's hotspot."   (+ a soft
//     expanding halo behind the pair, per the O+ connecting screenshot)
// WHY: these are the O+ steps my flow was missing — the consent wait (where the "hold near / accept"
// moment lives) and the hotspot join. Used by ClipSendingView before the ring appears.
// STATUS: compile-only (macOS CI is the gate); on-device UNVERIFIED.
import SwiftUI

struct OSharePeerLinkView: View {
    enum Phase: Equatable { case waitingAccept, connecting }

    let phase: Phase
    let localName: String        // "iPhone 15 pro"
    let peerName: String         // "OPPO Find X8 Pro"
    var peerShort: String = "oppo"
    var peerTint: Color = OShareColor.radarPeerFill

    var body: some View {
        VStack(spacing: 44) {
            ZStack {
                // connectingHalo — soft expanding circle behind the pair while joining the hotspot.
                // Centered behind the pair — the first CI render bulged right because the halo sat
                // in the same ZStack alignment as the (wider) device row.
                if phase == .connecting {
                    Circle().fill(OShareColor.radarRing)
                        .frame(width: 230, height: 230)
                        .offset(y: -14)   // align with the circles, not the captions below them
                }
                HStack(spacing: 10) {
                    device(short: "iPhone", caption: localName,
                           fill: OShareColor.radarSelfFill, fg: OShareColor.shareAppText)
                    dots
                    // linkIcon — chain glyph; on the waiting screen it sits on a light plate.
                    ZStack {
                        if phase == .waitingAccept {
                            Circle().fill(OShareColor.radarSelfFill.opacity(0.6))
                                .frame(width: 44, height: 44)
                        }
                        Image(systemName: "link")
                            .font(.system(size: 20, weight: .regular))
                            .foregroundColor(OShareColor.shareAppText)
                    }
                    dots
                    device(short: peerShort, caption: peerName, fill: peerTint, fg: OShareColor.onPrimary)
                }
            }
            VStack(spacing: 8) {
                Text(phase == .waitingAccept ? OShareStrings.waitingForRecipient : OShareStrings.connecting)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(OShareColor.shareAppText)
                    .multilineTextAlignment(.center)
                Text(phase == .waitingAccept ? OShareStrings.stayOnThisPage : OShareStrings.connectingToHotspot)
                    .font(OShareFont.panelSubtitle)
                    .foregroundColor(OShareColor.helpUsage)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
        }
    }

    // deviceCircle — 84pt circle (glyph + short label) with the device name captioned under it.
    private func device(short: String, caption: String, fill: Color, fg: Color) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(fill).frame(width: 84, height: 84)
                VStack(spacing: 2) {
                    Image(systemName: "iphone").font(.system(size: 26, weight: .light)).foregroundColor(fg)
                    Text(short).font(.system(size: 12, weight: .semibold)).foregroundColor(fg)
                }
            }
            // deviceCaption — full model name; O+ shows it complete, so allow 2 lines + shrink
            // rather than truncating to "iPhone 1…" (first CI render clipped it).
            Text(caption)
                .font(.system(size: 12))
                .foregroundColor(OShareColor.shareAppText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 110)
        }
    }

    // linkDots — three small grey dots on each side of the link icon.
    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { _ in
                Circle().fill(OShareColor.shareAppText).frame(width: 6, height: 6)
            }
        }
    }
}

struct OSharePeerLinkView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OSharePeerLinkView(phase: .waitingAccept, localName: "iPhone 15 pro", peerName: "OPPO Find X8 Pro")
            OSharePeerLinkView(phase: .connecting, localName: "iPhone 15 pro", peerName: "OPPO Find X8 Pro")
        }
    }
}

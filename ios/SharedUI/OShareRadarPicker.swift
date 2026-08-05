// OShareRadarPicker.swift — ClipDrop SharedUI (O+ Connect "Send files" device picker)
//
// WHAT: the RECIPIENT PICKER — the first screen after choosing files, rebuilt from the REAL O+ Connect
// iOS web UI (user screenshots 2026-08-05, connect.oppo.com): a radar of concentric grey rings with
// **this iPhone at the centre** (grey circle, "iPhone" glyph label + model caption under it) and each
// nearby peer as a circular tinted avatar placed around the rings, its device name captioned beneath.
// Tapping a peer selects it and starts the send. Screen chrome: back chevron + centred "Send files".
// WHY: replaces the invented Send/Receive chooser for the send path — the user's directive is that the
// picker must look like O+/PairDrop, not something I designed.
// FLOW: ClipHomeView (pick photos) → OShareRadarPicker (tap a device) → ClipSendingView (link/progress).
// STATUS: compile-only (macOS CI is the gate); on-device UNVERIFIED. Peer discovery is NOT wired — the
// clip currently knows exactly ONE peer (from the invocation URL), so the list is that single device
// until real discovery lands (transport phase).
import SwiftUI

/// One selectable device on the radar (name + tint + glyph), independent of transport.
struct RadarPeer: Identifiable, Equatable {
    let id: String
    let name: String          // caption under the avatar, e.g. "OPPO Find X8 Pro"
    let short: String         // text inside the avatar, e.g. "oppo"
    var tint: Color = OShareColor.radarPeerFill
    var textColor: Color = OShareColor.onPrimary
}

struct OShareRadarPicker: View {
    let localName: String                 // e.g. "iPhone 15 Pro" — caption under the centre avatar
    let peers: [RadarPeer]
    var onBack: () -> Void = {}
    var onSelect: (RadarPeer) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            OShareSendHeader(onBack: onBack)
            // radar is vertically CENTERED in the space under the header (matches the O+ shot).
            Spacer(minLength: 0)
            radar
            Spacer(minLength: 0)
        }
        .background(OShareColor.dialogSurface.ignoresSafeArea())
    }

    // radar — concentric grey rings; centre = this iPhone; peers laid out around the rings.
    private var radar: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                // ringBackdrop — 2 soft concentric circles (the O+ "radar" plate).
                ForEach(0..<2, id: \.self) { i in
                    Circle()
                        .fill(OShareColor.radarRing)
                        .frame(width: side * (0.95 - 0.30 * Double(i)),
                               height: side * (0.95 - 0.30 * Double(i)))
                        .position(c)
                }
                // localDeviceAvatar — grey circle at the CENTRE: "iPhone" glyph text + model caption.
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(OShareColor.radarSelfFill).frame(width: 96, height: 96)
                        VStack(spacing: 2) {
                            Image(systemName: "iphone")
                                .font(.system(size: 30, weight: .light))
                                .foregroundColor(OShareColor.shareAppText)
                            Text("iPhone").font(.system(size: 13, weight: .semibold))
                                .foregroundColor(OShareColor.shareAppText)
                        }
                    }
                    Text(localName).font(OShareFont.panelSubtitle)
                        .foregroundColor(OShareColor.shareAppText)
                }
                .position(c)

                // peerAvatars — tinted circles around the rings; tap one to send to it.
                ForEach(Array(peers.enumerated()), id: \.element.id) { idx, peer in
                    let a = angle(for: idx, of: peers.count)
                    let r = side * 0.34
                    peerAvatar(peer)
                        .position(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                }
            }
        }
        // No horizontal padding: in the O+ shot the outer ring runs nearly edge-to-edge, so the radar
        // diameter is the full screen width rather than width-minus-32.
        .frame(height: 460)
        .frame(maxWidth: .infinity)
    }

    // peerAvatar — 76pt tinted circle with the short brand text, device name captioned under it.
    private func peerAvatar(_ peer: RadarPeer) -> some View {
        Button { onSelect(peer) } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(peer.tint).frame(width: 76, height: 76)
                    VStack(spacing: 2) {
                        Image(systemName: "iphone")
                            .font(.system(size: 24, weight: .light))
                            .foregroundColor(peer.textColor)
                        Text(peer.short).font(.system(size: 11, weight: .semibold))
                            .foregroundColor(peer.textColor)
                    }
                }
                Text(peer.name).font(.system(size: 12))
                    .foregroundColor(OShareColor.shareAppText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .buttonStyle(.plain)
    }

    /// Spread peers around the ring starting at the top-ish, so 1 peer sits upper-right like the O+ shot.
    private func angle(for index: Int, of count: Int) -> Double {
        let step = (2 * Double.pi) / Double(max(count, 1))
        return -Double.pi / 3 + step * Double(index)
    }
}

/// OShareSendHeader — the shared "Send files" nav bar (back chevron left, centred title) used by every
/// screen of the O+ send flow (picker, waiting, connecting, sending, completed).
struct OShareSendHeader: View {
    var title: String = OShareStrings.sendFiles
    var onBack: () -> Void = {}

    var body: some View {
        ZStack {
            Text(title).font(.system(size: 17, weight: .semibold))
                .foregroundColor(OShareColor.shareAppText)
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(OShareColor.shareAppText)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).frame(height: 44)
    }
}

struct OShareRadarPicker_Previews: PreviewProvider {
    static var previews: some View {
        OShareRadarPicker(localName: "iPhone 15 Pro", peers: [
            RadarPeer(id: "1", name: "OnePlus 13", short: "1+", tint: OShareColor.radarPeerAlt),
            RadarPeer(id: "2", name: "OPPO Find X8 Pro", short: "oppo"),
        ])
    }
}

// AirDropGlyph.swift — ClipDrop SharedUI (App Clip entry mark · user steer 2026-08-04)
//
// WHAT: airDropGlyph — a broadcast/AirDrop-style mark: three concentric arcs fanning UPWARD from a
// solid dot at the base, tinted the O+ primary blue. WHERE: ClipHomeView shows it in the centre of the
// App Clip's first screen IN PLACE of the "ClipDrop" text title, so the entry reads like a quick
// AirDrop-style share (per the user's 2026-08-04 steer). No state — purely decorative.
// COINED art: O+ Connect has no clip logo; this is an AirDrop-like glyph, flagged.
import SwiftUI

struct AirDropGlyph: View {
    var color: Color = OShareColor.primary

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let anchor = CGPoint(x: w / 2, y: h * 0.80)     // waves emanate upward from here
            let lw = h * 0.055
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let r = h * (0.24 + 0.20 * Double(i))
                    Path { p in
                        // waves fan UPWARD: the minor arc through 270° (up). CI render proved clockwise:true
                        // drew it below the dot (inverted AirDrop); clockwise:false puts it above.
                        p.addArc(center: anchor, radius: r,
                                 startAngle: .degrees(210), endAngle: .degrees(330), clockwise: false)
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: lw, lineCap: .round))
                }
                // baseDot — the solid emitter dot the waves fan out from.
                Circle().fill(color).frame(width: h * 0.13, height: h * 0.13).position(anchor)
            }
        }
    }
}

struct AirDropGlyph_Previews: PreviewProvider {
    static var previews: some View {
        AirDropGlyph().frame(width: 84, height: 84).padding()
    }
}

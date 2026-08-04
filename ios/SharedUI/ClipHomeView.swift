// ClipHomeView.swift — ClipDrop SharedUI (App Clip entry chooser · user steer 2026-08-04)
//
// WHAT: the App Clip's FIRST screen after the user taps "Open" on Apple's system App-Clip card. A small,
// deliberately-simplified chooser (NOT the full O+ Connect app): the app name + two big buttons —
// **Send** (colorful capsule → opens the system photo picker, then runs the send flow) and **Receive**
// (plain capsule → starts the receive flow). WHY: the user asked for a minimal clip with just Send/Receive,
// keeping the extracted O+/iOS look (OShareButton, tokens). WHERE: ClipApp routes `.launched(inv)` here.
// The full O+ share panel (OShareSendScreen/searching) stays available for the full app. STATUS: compiles
// on CI; the receive byte source is a placeholder until R3 (real transport).
import SwiftUI

public struct ClipHomeView: View {
    let invocation: Invocation
    public init(invocation: Invocation) { self.invocation = invocation }

    private enum Dest: Int, Identifiable { case send, receive; var id: Int { rawValue } }
    @State private var dest: Dest?

    public var body: some View {
        VStack(spacing: 0) {
            Spacer()
            // appTitle — "ClipDrop", 28pt semibold.
            Text("ClipDrop")
                .font(.system(size: 28, weight: .semibold))
                .foregroundColor(OShareColor.shareAppText)
            // subtitle — one-line hint (COINED, flagged: no O+ source for the chooser).
            Text("Send or receive files")
                .font(OShareFont.panelSubtitle)
                .foregroundColor(OShareColor.helpUsage)
                .padding(.top, 4)
            Spacer()
            VStack(spacing: 12) {
                // sendButton — colorful capsule; opens the system photo picker.
                OShareButton(OShareStrings.clipSend, fillWidth: true) { dest = .send }
                // receiveButton — plain (borderless) capsule; starts receiving.
                OShareButton(OShareStrings.clipReceive, kind: .plain, fillWidth: true) { dest = .receive }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 40)
        }
        .fullScreenCover(item: $dest) { d in
            switch d {
            case .send:    ClipSendRootView(invocation: invocation, autoPickOnAppear: true)
            case .receive: ReceiveRootView(coordinator: .forInvocation(invocation))
            }
        }
    }
}

struct ClipHomeView_Previews: PreviewProvider {
    static var previews: some View {
        let inv = Invocation(url: URL(string: "https://x/s?ssid=N&pass=p&host=h&port=1&code=c&name=Pixel")!)!
        return Group {
            ClipHomeView(invocation: inv).preferredColorScheme(.light)
            ClipHomeView(invocation: inv).preferredColorScheme(.dark)
        }
    }
}

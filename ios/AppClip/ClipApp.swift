import SwiftUI

/// App Clip entry point. iOS delivers the invocation URL via an NSUserActivity
/// of type NSUserActivityTypeBrowsingWeb (the universal link the card opened).
/// Mac-build-UNVERIFIED.
@main
struct ClipApp: App {
    @State private var invocation: Invocation?

    var body: some Scene {
        WindowGroup {
            Group {
                if let inv = invocation {
                    ClipSendView(invocation: inv)
                } else {
                    WaitingView()
                }
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL, let inv = Invocation(url: url) {
                    invocation = inv
                }
            }
        }
    }
}

struct WaitingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Opening…").foregroundStyle(.secondary)
        }
    }
}

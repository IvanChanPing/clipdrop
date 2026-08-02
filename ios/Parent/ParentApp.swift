import SwiftUI

/// Near-empty parent app that hosts the App Clip embed (an App Clip must ship inside a parent).
/// Grows into the receive-phase host later. Mac-build-UNVERIFIED.
@main
struct ParentApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down")
                Text("Install ClipDrop to receive files").foregroundStyle(.secondary)
            }
        }
    }
}

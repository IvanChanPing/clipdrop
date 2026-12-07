// HostApp.swift — ProbeHost: the normal (non-clip) app; the CONTROL for the App Clip probe.
import SwiftUI

@main
struct HostApp: App {
    var body: some Scene {
        WindowGroup { ProbeView(probe: Probe(role: "host")) }
    }
}

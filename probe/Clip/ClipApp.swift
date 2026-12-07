// ClipApp.swift — ProbeClip: a real App Clip (on-demand-install-capable) running the same probe.
import SwiftUI

@main
struct ClipApp: App {
    var body: some Scene {
        WindowGroup { ProbeView(probe: Probe(role: "clip")) }
    }
}

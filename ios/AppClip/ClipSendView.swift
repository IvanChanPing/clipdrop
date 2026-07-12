import SwiftUI
import PhotosUI

/// The whole make-or-break send UI: pick photos -> join the Android hotspot -> push bytes.
/// Foreground-only (clips can't run in the background). Mac-build-UNVERIFIED.
struct ClipSendView: View {
    let invocation: Invocation

    @State private var picks: [PhotosPickerItem] = []
    @State private var status: String = "Ready"
    @State private var progress: Double = 0
    @State private var sending = false

    var body: some View {
        VStack(spacing: 20) {
            Text("Send photos to \(invocation.name)").font(.title2.bold())

            PhotosPicker(selection: $picks, matching: .images) {
                Label(picks.isEmpty ? "Choose photos" : "\(picks.count) selected",
                      systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity).padding().background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            Button {
                Task { await send() }
            } label: {
                Text(sending ? "Sending…" : "Send").frame(maxWidth: .infinity).padding()
            }
            .buttonStyle(.borderedProminent)
            .disabled(picks.isEmpty || sending)

            if sending { ProgressView(value: progress) }
            Text(status).font(.footnote).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
    }

    private func send() async {
        sending = true; defer { sending = false }
        status = "Joining \(invocation.ssid)…"
        do {
            try await HotspotJoiner.join(ssid: invocation.ssid, pass: invocation.pass)
        } catch {
            status = "Wi-Fi join failed: \(error.localizedDescription)"; return
        }
        defer { HotspotJoiner.remove(ssid: invocation.ssid) }

        // Load selected photos into memory (foreground; clips have no background transfer).
        var files: [Data] = []
        for item in picks {
            if let data = try? await item.loadTransferable(type: Data.self), let data { files.append(data) }
        }
        guard !files.isEmpty else { status = "No photos loaded"; return }

        status = "Connecting to \(invocation.host):\(invocation.port)…"
        do {
            let sender = FileSender(host: invocation.host, port: invocation.port, code: invocation.code)
            try await sender.connect()
            for (i, data) in files.enumerated() {
                try await sender.sendFrame(data)
                progress = Double(i + 1) / Double(files.count)
                status = "Sent \(i + 1)/\(files.count)"
            }
            try await sender.finish()
            status = "Done — sent \(files.count) photo(s)"
        } catch {
            status = "Send failed: \(error.localizedDescription)"
        }
    }
}

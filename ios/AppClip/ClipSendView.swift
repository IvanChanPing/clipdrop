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
            Text("Photos only").font(.caption).foregroundStyle(.secondary)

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
        sending = true
        var joinedHotspot = false
        defer {
            if joinedHotspot {
                HotspotJoiner.remove(ssid: invocation.ssid)
                DiagLog.log("hotspot config removed ssid=\(invocation.ssid)")
            }
            DiagLog.flush()
            sending = false
        }
        DiagLog.log("send started picks=\(picks.count) host=\(invocation.host) port=\(invocation.port) ssid=\(invocation.ssid)")

        // Stage every pick to a temp file BEFORE joining the hotspot: iCloud-backed originals
        // need internet and the hotspot has none. Keep only metadata — never all bytes in RAM.
        var staged: [StagedFile] = []
        defer { for f in staged { try? FileManager.default.removeItem(at: f.url) } }
        var skipped = 0
        for (i, item) in picks.enumerated() {
            status = "Preparing \(i + 1)/\(picks.count)…"
            let type = item.supportedContentTypes.first
            let ext = type?.preferredFilenameExtension ?? "jpg"
            let mime = type?.preferredMIMEType ?? "application/octet-stream"
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                skipped += 1
                DiagLog.log("stage skipped index=\(i)")
                continue
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            do { try data.write(to: url) } catch {
                DiagLog.log("stage failed index=\(i) error=\(error.localizedDescription)")
                status = "Couldn't stage photos: \(error.localizedDescription)"; return
            }
            staged.append(StagedFile(url: url, size: Int64(data.count), ext: ext, mime: mime))
        }
        DiagLog.log("stage complete staged=\(staged.count) skipped=\(skipped)")
        guard !staged.isEmpty else {
            DiagLog.log("done err no photos loaded")
            status = "No photos loaded"; return
        }

        status = "Joining \(invocation.ssid)…"
        do {
            try await HotspotJoiner.join(ssid: invocation.ssid, pass: invocation.pass)
            joinedHotspot = true
            DiagLog.log("hotspot join ok ssid=\(invocation.ssid)")
        } catch {
            DiagLog.log("hotspot join failed ssid=\(invocation.ssid) error=\(error.localizedDescription)")
            status = "Wi-Fi join failed: \(error.localizedDescription)"; return
        }

        status = "Connecting to \(invocation.host):\(invocation.port)…"
        do {
            let sender = FileSender(host: invocation.host, port: invocation.port, code: invocation.code)
            try await sender.connect()
            DiagLog.log("connect ok host=\(invocation.host) port=\(invocation.port)")
            let totalBytes = staged.reduce(Int64(0)) { $0 + $1.size }
            var sentBytes: Int64 = 0
            for (i, file) in staged.enumerated() {
                // Name convention matches tools/mimic_sender.py: IMG_%04d from the 0-based index.
                try await sender.sendMeta(name: String(format: "IMG_%04d.%@", i, file.ext),
                                          mime: file.mime, size: file.size,
                                          index: i, count: staged.count)
                let handle = try FileHandle(forReadingFrom: file.url)
                defer { try? handle.close() }
                while let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
                    try await sender.sendRaw(chunk)
                    sentBytes += Int64(chunk.count)
                    progress = totalBytes > 0 ? Double(sentBytes) / Double(totalBytes) : 1
                }
                status = "Sent \(i + 1)/\(staged.count)"
                DiagLog.log("file sent index=\(i) size=\(file.size) name=IMG_\(String(format: "%04d", i)).\(file.ext)")
            }
            try await sender.finish()       // waits for the DONE OK — only then claim Done
            DiagLog.log("done ok sent=\(staged.count) skipped=\(skipped)")
            status = skipped > 0
                ? "Done — sent \(staged.count) photo(s); \(skipped) couldn't be loaded"
                : "Done — sent \(staged.count) photo(s)"
        } catch {
            DiagLog.log("done err \(error.localizedDescription)")
            status = "Joined Wi-Fi but couldn't reach \(invocation.host):\(invocation.port): \(error.localizedDescription)"
        }
    }
}

/// Metadata of a photo staged to a temp file before the hotspot join (bytes stay on disk).
private struct StagedFile {
    let url: URL
    let size: Int64
    let ext: String
    let mime: String
}

import SwiftUI
import PhotosUI
import StoreKit
import UIKit

/// The whole make-or-break send UI ("Send photos to <name>" screen, the App Clip's only screen):
/// pick photos -> join the Android hotspot -> push bytes. Foreground-only (clips can't run in the
/// background), so the idle timer is held off for the duration of a run.
///
/// Controls: "Choose photos" (PhotosPicker), "Send", "Cancel" (only while sending), "Try again"
/// (only after a failed/cancelled run), and Apple's StoreKit get-the-full-app overlay after success.
/// Status text under the bar is the single source of user-visible progress/errors; every step also
/// goes to DiagLog, which auto-uploads after the hotspot is torn down.
///
/// Status: compiles on real macOS (GitHub Actions, Xcode 16.4). On-device behaviour UNVERIFIED —
/// closed by docs/DEVICE_TEST.md §6.
struct ClipSendView: View {
    let invocation: Invocation

    @State private var picks: [PhotosPickerItem] = []
    @State private var status: String = "Ready"
    @State private var progress: Double = 0
    @State private var sending = false
    /// Live sender for the run in flight — held so the Cancel button can abort it. nil when idle.
    @State private var sender: FileSender?
    /// True once the user taps Cancel, so the catch block can say "Cancelled" instead of an error.
    @State private var cancelRequested = false
    /// Drives the "Try again" button: set when a run ends without reaching Done.
    @State private var failed = false
    /// Drives the StoreKit "get the full app" overlay after a successful send.
    @State private var showGetFullApp = false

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

            if sending {
                // sendProgressBar — thin horizontal determinate bar under the Send button,
                // 0-1 across the whole batch (bytes sent / total staged bytes).
                ProgressView(value: progress)
                // cancelSendButton — small plain red "Cancel" text button below the bar,
                // only while a send is running; aborts the NWConnection mid-transfer.
                Button("Cancel", role: .destructive) {
                    cancelRequested = true
                    sender?.cancel()
                }
                .font(.footnote)
            } else if failed {
                // retrySendButton — small plain "Try again" text button shown after a failed or
                // cancelled run; re-runs the whole send (re-stage, re-join, re-connect).
                Button("Try again") { Task { await send() } }
                    .font(.footnote)
            }
            Text(status).font(.footnote).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
        // getFullAppOverlay — Apple's StoreKit card that slides up from the bottom edge offering the
        // full ClipDrop app, shown once a send completes (a clip can't receive/save files itself).
        // NOTE: only renders for a clip the App Store knows about; in a dev / Local-Experience build
        // it may show nothing. That is expected and is NOT a send failure.
        .appStoreOverlay(isPresented: $showGetFullApp) {
            SKOverlay.AppClipConfiguration(position: .bottom)
        }
    }

    /// Runs on the main actor: it mutates @State throughout and touches UIApplication.shared
    /// (MainActor-isolated). At runtime it already inherited MainActor from the Button action;
    /// this makes that explicit so it stays legal under strict concurrency.
    @MainActor
    private func send() async {
        sending = true
        failed = false
        cancelRequested = false
        // A clip can only transfer in the foreground, so a screen sleep would kill the connection
        // mid-send. Held only for the duration of this run and always cleared in the defer below.
        UIApplication.shared.isIdleTimerDisabled = true
        var joinedHotspot = false
        var succeeded = false
        defer {
            if joinedHotspot {
                HotspotJoiner.remove(ssid: invocation.ssid)
                DiagLog.log("hotspot config removed ssid=\(invocation.ssid)")
            }
            UIApplication.shared.isIdleTimerDisabled = false
            DiagLog.flush()
            sender = nil
            failed = !succeeded
            showGetFullApp = succeeded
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
        var filesCompleted = 0
        do {
            let sender = FileSender(host: invocation.host, port: invocation.port, code: invocation.code)
            self.sender = sender          // publish it so the Cancel button can abort this run
            try await sender.connect()
            DiagLog.log("connect ok host=\(invocation.host) port=\(invocation.port)")
            let totalBytes = staged.reduce(Int64(0)) { $0 + $1.size }
            var sentBytes: Int64 = 0
            for (i, file) in staged.enumerated() {
                // Name convention matches tools/mimic_sender.py: IMG_%04d from the 0-based index.
                let name = String(format: "IMG_%04d.%@", i, file.ext)
                try await sender.sendMeta(name: name,
                                          mime: file.mime, size: file.size,
                                          index: i, count: staged.count)
                let handle = try FileHandle(forReadingFrom: file.url)
                defer { try? handle.close() }
                while let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
                    try await sender.sendRaw(chunk)
                    sentBytes += Int64(chunk.count)
                    progress = totalBytes > 0 ? Double(sentBytes) / Double(totalBytes) : 1
                    status = "Sending \(i + 1)/\(staged.count) — \(Int(progress * 100))%"
                }
                filesCompleted += 1
                status = "Sent \(i + 1)/\(staged.count)"
                DiagLog.log("file sent index=\(i) size=\(file.size) name=\(name)")
            }
            try await sender.finish()       // waits for the DONE OK — only then claim Done
            DiagLog.log("done ok sent=\(staged.count) skipped=\(skipped)")
            status = skipped > 0
                ? "Done — sent \(staged.count) photo(s); \(skipped) couldn't be loaded"
                : "Done — sent \(staged.count) photo(s)"
            succeeded = true
        } catch {
            DiagLog.log("done err cancelled=\(cancelRequested) completed=\(filesCompleted) \(error.localizedDescription)")
            // A user cancel surfaces as a connection error too, so report it as a cancel, not a fault.
            // Either way the receiver keeps whole files only, so say how many actually landed.
            status = cancelRequested
                ? "Cancelled — \(filesCompleted) of \(staged.count) photo(s) sent"
                : "Joined Wi-Fi but couldn't reach \(invocation.host):\(invocation.port): \(error.localizedDescription)"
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

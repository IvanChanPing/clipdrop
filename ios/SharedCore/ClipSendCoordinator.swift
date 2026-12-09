// ClipSendCoordinator.swift — ClipDrop SharedCore (docs/UI_BUILD_PLAN.md Phase D · docs/DECISIONS.md)
//
// NOTE: now in SharedCore — the SAME send flow drives the App Clip AND the full app (ParentApp). The clip
// offers the full app after a send (offersInstall=true); the full app suppresses that (offersInstall=false).
//
// WHAT: the send-flow coordinator + its host view. `ClipSendCoordinator` (@MainActor ObservableObject)
// owns the real transfer — it absorbs the behaviour that used to live in ClipSendView.send() (stage
// picks to temp, hold the idle timer, join the Android hotspot, run PROTOCOL v0 via FileSender, stream
// chunks, DiagLog) and EMITS `OShareSendScreenState` so the O+ `OShareSendScreen` renders it. This is
// the Phase-D seam: UI is a pure function of the state; the coordinator produces the state.
// `ClipSendRootView` hosts the coordinator + the PhotosPicker and is what ClipApp routes `.launched` to
// (replacing the invented ClipSendView presentation — review5 finding 3).
//
// FLOW / STATE MAP: launched → (pick photos) ready → startSending: transferring, receiver tile goes
// pending (waiting on HELLO / second tap → shows the "hold near" hint) → connecting → receiving(%) →
// done (+ install offer). Cancel/failure → failed + canceled/disconnected tile.
// STATUS: compile-only (no Mac); on-device behaviour UNVERIFIED — the working send path this is ported
// from was itself compile-verified only. DiagLog auto-uploads (no user courier).
import SwiftUI
import PhotosUI
import UIKit
import CoreTransferable
import UniformTypeIdentifiers
import CryptoKit

@MainActor
final class ClipSendCoordinator: ObservableObject {
    @Published var state: OShareSendScreenState
    /// Small thumbnails of the first 3 picked photos for the send screen's strip above the ring
    /// (approved design 2026-12-08). Videos/unknown types leave a grey slot. Loaded off the main thread
    /// with ImageIO downsampling (FlowThumbnail), never affecting the transfer itself.
    @Published var thumbnails: [UIImage] = []
    private var thumbTask: Task<Void, Never>?
    let invocation: Invocation

    private var picks: [PhotosPickerItem] = []
    private var fileURLs: [URL] = []
    private var sender: FileSender?
    private let connectionProviderFactory: () -> SendConnectionProvider
    private var connectionProvider: SendConnectionProvider?
    private var cancelRequested = false
    private var sendTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var activeGeneration: UInt64?
    private var invocationConsumed = false
    private var waitingForHello = false
    private let joinHotspot: (String, String) async throws -> Void

    /// When true (the clip), a completed send offers the full app; the full app passes false.
    let offersInstall: Bool

    init(invocation: Invocation,
         offersInstall: Bool = true,
         connectionProviderFactory: (() -> SendConnectionProvider)? = nil,
         joinHotspot: ((String, String) async throws -> Void)? = nil) {
        self.invocation = invocation
        self.offersInstall = offersInstall
        self.joinHotspot = joinHotspot ?? { try await HotspotJoiner.join(ssid: $0, pass: $1) }
        self.connectionProviderFactory = connectionProviderFactory
            ?? { OutboundSendConnectionProvider(host: invocation.host, port: invocation.port) }
        // receiverTile — the ONE Android receiver in the panel's device list; its transfer state is the ring.
        let tile = OShareDeviceTileState(id: "android", name: invocation.name, glyphAsset: "icon_mobile")
        // title: OShareStrings.panelTitle ("ClipDrop", user choice 2026-12-07).
        // localDevice: UIDevice.name is empty inside a clip (memory), so a generic label is used.
        let panel = OSharePanelViewState(title: OShareStrings.panelTitle,
                                         localDeviceName: "iPhone", localDeviceModel: "iPhone",
                                         panel: .deviceList(my: [tile], other: []))
        state = OShareSendScreenState(panel: panel, phase: .launched)
    }

    /// Set the single receiver tile's transfer state (keeps tile ring + screen state in sync — the one producer).
    private func setTile(_ t: OShareTransferState) {
        guard case .deviceList(var my, let other) = state.panel.panel, var first = my.first else { return }
        first.transfer = t
        my[0] = first
        state.panel.panel = .deviceList(my: my, other: other)
    }

    /// PhotosPicker selection changed (from ClipSendRootView).
    func picked(_ items: [PhotosPickerItem]) {
        picks = items
        state.pickedCount = items.count
        // Same type the staging step sends as the file's MIME (supportedContentTypes.first), so the label matches.
        state.pickedKind = FlowItemKind.of(mimes: items.map { $0.supportedContentTypes.first?.preferredMIMEType ?? "" })
        loadThumbnails(items)
        if items.isEmpty {
            state.phase = .launched
        } else if state.phase == .launched || state.phase == .picking {
            state.phase = .ready
        }
    }

    /// Document-picker selection (from ClipFilePickerView's "Files" card).
    func pickedFiles(_ urls: [URL]) {
        fileURLs = urls
        state.pickedCount = urls.count
        state.pickedKind = FlowItemKind.of(mimes: urls.map { UTType(filenameExtension: $0.pathExtension)?.preferredMIMEType ?? "" })
        loadFileThumbnails(urls)
        if urls.isEmpty {
            state.phase = .launched
        } else if state.phase == .launched || state.phase == .picking {
            state.phase = .ready
        }
    }

    /// Thumbnails for picked photos: image items only, first 3, decoded + downsampled off the main thread.
    /// A failed load just leaves that slot grey (logged); it never blocks or fails the send.
    private func loadThumbnails(_ items: [PhotosPickerItem]) {
        thumbTask?.cancel()
        thumbnails = []
        let first = Array(items.prefix(3))
        thumbTask = Task { [weak self] in
            var out: [UIImage] = []
            for item in first {
                if Task.isCancelled { return }
                guard item.supportedContentTypes.contains(where: { $0.conforms(to: .image) }) else { continue }
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    DiagLog.log("thumbnail load failed"); continue
                }
                if let img = await Task.detached(priority: .utility, operation: { FlowThumbnail.make(from: data) }).value {
                    out.append(img)
                }
            }
            if Task.isCancelled { return }
            self?.thumbnails = out
        }
    }

    /// Thumbnails for picked Files that are images (security-scoped read, off the main thread).
    private func loadFileThumbnails(_ urls: [URL]) {
        thumbTask?.cancel()
        thumbnails = []
        let first = Array(urls.prefix(3))
        thumbTask = Task { [weak self] in
            let out = await Task.detached(priority: .utility) { () -> [UIImage] in
                first.compactMap { u in
                    let scoped = u.startAccessingSecurityScopedResource()
                    defer { if scoped { u.stopAccessingSecurityScopedResource() } }
                    return FlowThumbnail.make(fileURL: u)
                }
            }.value
            if Task.isCancelled { return }
            self?.thumbnails = out
        }
    }

    /// User cancel (Cancel button while transferring). Aborts the in-flight NWConnection.
    func cancel() {
        cancelRequested = true
        sendTask?.cancel()
        connectionProvider?.cancel()
        sender?.cancel()
    }

    /// Reset for a fresh pick from the chooser: aborts any in-flight send and clears staged picks + state,
    /// so re-opening "Choose files" starts clean (fable review 2026-08-04).
    func reset() {
        generation &+= 1
        cancelRequested = true
        sendTask?.cancel()
        connectionProvider?.cancel()
        sender?.cancel()
        picks = []
        fileURLs = []
        thumbTask?.cancel()
        thumbnails = []
        state.pickedCount = 0
        state.phase = .launched
        state.showInstallOffer = false
        state.waitingForSecondTap = false
        setTile(.idle)
    }

    /// Purpose: owns one send attempt across all picker, retry and full-app entry points.
    /// Invocation: existing views await startSending; Cancel/reset cancel this owned task too.
    /// Contract: duplicate starts are ignored; a reset retires the generation and a fresh start waits for
    /// its teardown before reusing hotspot/idle-timer ownership. Stale callbacks cannot publish UI state.
    /// Verification: SendReliabilityTests injects a suspended hotspot join to test cancel/reset races.
    func startSending() async {
        let requestedGeneration = generation
        if let prior = sendTask {
            guard activeGeneration != requestedGeneration else { return }
            await prior.value
            guard generation == requestedGeneration, !Task.isCancelled else { return }
        }
        guard sendTask == nil, !Task.isCancelled else { return }
        guard !invocationConsumed else {
            state.needsNewTap = true
            state.phase = .failed; setTile(.disconnected)
            return
        }
        cancelRequested = false
        generation &+= 1
        let attempt = generation
        activeGeneration = attempt
        let task = Task { await runSend(attempt: attempt) }
        sendTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func attemptIsActive(_ attempt: UInt64) -> Bool {
        generation == attempt && !cancelRequested && !Task.isCancelled
    }

    /// Purpose: runs the original send sequence under the attempt owner's lifetime.
    /// Invocation: startSending only; the captured selections are immutable for this attempt.
    /// Contract: checks retirement after asynchronous boundaries; teardown finishes before clearing
    /// sendTask. Preserves existing progress states, presentation and the 600ms completion hold.
    /// Verification: coordinator race tests and existing simulator transfer scenarios.
    private func runSend(attempt: UInt64) async {
        defer { activeGeneration = nil; sendTask = nil }
        guard attemptIsActive(attempt) else { return }
        let picks = self.picks, fileURLs = self.fileURLs
        // The Android consumed this link's one-time code on the previous attempt; re-running would only
        // dial a listener that is gone. The screens ask for a new tap instead (needsNewTap).
        guard !state.needsNewTap else {
            DiagLog.log("send refused: invocation already used, needs a new tap")
            state.phase = .failed; setTile(.disconnected); return
        }
        state.phase = .transferring
        state.showInstallOffer = false
        setTile(.pending)                                  // waiting to connect / for the second tap
        state.waitingForSecondTap = false
        UIApplication.shared.isIdleTimerDisabled = true    // a clip transfers foreground-only

        var joinedHotspot = false
        var succeeded = false
        defer {
            if joinedHotspot { HotspotJoiner.remove(ssid: invocation.ssid); DiagLog.log("hotspot config removed") }
            UIApplication.shared.isIdleTimerDisabled = false
            DiagLog.flush()
            if !succeeded { sender?.cancel() }
            sender = nil
            connectionProvider?.cancel()
            connectionProvider = nil
            waitingForHello = false
            if generation == attempt {
                state.phase = succeeded ? .done : .failed
                state.showInstallOffer = succeeded && offersInstall   // clip offers install; full app suppresses
                if succeeded { setTile(.done) }
                else if cancelRequested || Task.isCancelled { setTile(.canceled) }
            }
        }
        DiagLog.log("send started picks=\(picks.count)")

        // Stage each pick to a temp file BEFORE joining the hotspot (iCloud originals need internet).
        var staged: [StagedFile] = []
        defer { for f in staged { try? FileManager.default.removeItem(at: f.url) } }
        // FileRepresentation copies disk-to-disk. If the provider can't vend a file representation,
        // the item is skipped visibly; there is no whole-Data fallback that can exceed App Clip memory.
        var skipped = 0
        for (i, item) in picks.enumerated() {
            guard attemptIsActive(attempt) else { return }
            DiagLog.log("staging \(i + 1)/\(picks.count)")
            let type = item.supportedContentTypes.first
            let ext = type?.preferredFilenameExtension ?? "jpg"
            let mime = type?.preferredMIMEType ?? "application/octet-stream"
            if let f = try? await item.loadTransferable(type: StagedPickerFile.self),
               let size = fileSize(at: f.url) {
                DiagLog.log("staged via file-url index=\(i) size=\(size)")
                staged.append(StagedFile(url: f.url, size: size, ext: ext, mime: mime))
                guard attemptIsActive(attempt) else { return }
                continue
            }
            guard attemptIsActive(attempt) else { return }
            skipped += 1
            DiagLog.log("stage skipped no-file-representation index=\(i)")
        }
        // Stage picked Files (document picker) too — read security-scoped, copy to temp.
        for (i, u) in fileURLs.enumerated() {
            guard attemptIsActive(attempt) else { return }
            DiagLog.log("staging file \(i + 1)/\(fileURLs.count)")
            let scoped = u.startAccessingSecurityScopedResource()
            defer { if scoped { u.stopAccessingSecurityScopedResource() } }
            // C2 FIX: copyItem is disk-to-disk; Data(contentsOf:) used to pull the whole file into RAM.
            let ext = u.pathExtension.isEmpty ? "bin" : u.pathExtension
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            do { try FileManager.default.copyItem(at: u, to: temp) } catch {
                skipped += 1
                DiagLog.log("file stage skipped index=\(i) \(error.localizedDescription)"); continue
            }
            guard let size = fileSize(at: temp) else {
                skipped += 1; DiagLog.log("file stage size unreadable index=\(i)"); continue
            }
            staged.append(StagedFile(url: temp, size: size, ext: ext, mime: "application/octet-stream"))
        }
        guard !staged.isEmpty else { DiagLog.log("no files loaded"); setTile(.disconnected); return }
        // A partial stage would silently drop selected items and still show "Done" (no status-line UI
        // exists to say "N skipped"). Treat any un-stageable selection as a visible failure instead of
        // faking clean success on a subset.
        if skipped > 0 {
            DiagLog.log("staging incomplete skipped=\(skipped) staged=\(staged.count)")
            setTile(.disconnected); return
        }
        guard attemptIsActive(attempt) else { return }

        // ONE gate before any connection (user 2026-12-09): Wi-Fi Aware only when BOTH phones have it (tag aw=1 +
        // this iPhone) and they are already paired (ClipAwarePairButton / Apple's device picker); otherwise Wi-Fi
        // Direct. Exactly one path is used: no attempt that fails and then retries over the other one.
        var awareSender: FileSender?
        let useAware = await ClipAwareConnector.gate(androidAware: invocation.awareAvailable)
        guard attemptIsActive(attempt) else { return }
        if useAware {
            setTile(.connecting)
            if let awareConnection = await ClipAwareConnector().pairedConnection(timeout: 8) {
                guard attemptIsActive(attempt) else { awareConnection.cancel(); return }
                let candidate = FileSender(connection: awareConnection, code: invocation.code)
                candidate.onWaitingForSecondTap = { [weak self] in
                    Task { @MainActor in
                        guard let self, self.attemptIsActive(attempt), self.waitingForHello else { return }
                        self.setTile(.pending)
                        self.state.waitingForSecondTap = true
                    }
                }
                self.sender = candidate
                waitingForHello = true
                do {
                    try await candidate.connect(timeout: 12)
                    waitingForHello = false
                    awareSender = candidate
                    invocationConsumed = true
                    state.needsNewTap = true
                    DiagLog.log("aware: connected, HELLO accepted")
                } catch SendError.rejected(let reason) {
                    waitingForHello = false
                    DiagLog.log("aware: Android rejected \(reason)")
                    if generation == attempt { setTile(.disconnected) }
                    return
                } catch SendError.cancelled {
                    waitingForHello = false
                    DiagLog.log("aware: cancelled by the user")
                    return
                } catch {
                    waitingForHello = false
                    candidate.cancel()
                    self.sender = nil
                    DiagLog.log("aware: failed (\(error.localizedDescription))")
                    if generation == attempt { setTile(.disconnected) }
                    return
                }
                guard attemptIsActive(attempt) else { return }
            } else {
                DiagLog.log("aware: paired Android not found nearby")
                if generation == attempt { setTile(.disconnected) }
                return
            }
        }

        // Wi-Fi Direct: join the Android's network (the gate chose it; Wi-Fi Aware was not tried).
        if !useAware {
        DiagLog.log("hotspot join requested")
        setTile(.connecting)
        do {
            try await joinHotspot(invocation.ssid, invocation.pass)
            joinedHotspot = true
            guard attemptIsActive(attempt) else { return }
            DiagLog.log("hotspot join ok")
        } catch {
            DiagLog.log("hotspot join failed \(error.localizedDescription)")
            if generation == attempt { setTile(.disconnected) }
            return
        }
        }

        // Connect + stream PROTOCOL v0.
        DiagLog.log("connecting")
        do {
            let s: FileSender
            if let aware = awareSender {
                s = aware   // already connected over Wi-Fi Aware, HELLO accepted
            } else {
            let provider = connectionProviderFactory()
            connectionProvider = provider
            provider.onStatus = { status in
                DiagLog.log("connection provider status=\(String(describing: status))")
            }
            let connection = try await provider.acquire()
            invocationConsumed = true
            guard attemptIsActive(attempt) else { connection.cancel(); return }
            state.needsNewTap = true   // Android accepted the bootstrap: the one-time code is spent
            DiagLog.log("invocation consumed by Android")
            let hotspotSender = FileSender(connection: connection, code: invocation.code)
            // While FileSender blocks on the (possibly held-until-tap-2) HELLO reply, show the O+ waiting
            // state + "hold near" hint. Fired off the main actor → hop back.
            hotspotSender.onWaitingForSecondTap = { [weak self] in
                Task { @MainActor in
                    guard let self, self.attemptIsActive(attempt), self.waitingForHello else { return }
                    self.setTile(.pending)
                    self.state.waitingForSecondTap = true
                }
            }
            self.sender = hotspotSender
            waitingForHello = true
            try await hotspotSender.connect()
            waitingForHello = false
            s = hotspotSender
            }
            guard attemptIsActive(attempt) else { return }
            state.waitingForSecondTap = false
            setTile(.connecting)
            let totalBytes = staged.reduce(Int64(0)) { $0 + $1.size }
            var sentBytes: Int64 = 0
            for (i, file) in staged.enumerated() {
                let name = String(format: "IMG_%04d.%@", i, file.ext)
                try await s.sendMeta(name: name, mime: file.mime, size: file.size, index: i, count: staged.count)
                guard attemptIsActive(attempt) else { return }
                let handle = try FileHandle(forReadingFrom: file.url)
                defer { try? handle.close() }
                // SHA-256 of exactly the bytes put on the wire (the picker's export, not the library
                // original), so a test can prove the receiver stored them byte-for-byte.
                var digest = SHA256()
                while let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
                    digest.update(data: chunk)
                    try await s.sendRaw(chunk)
                    guard attemptIsActive(attempt) else { return }
                    sentBytes += Int64(chunk.count)
                    // C6: sentBytes counts bytes NWConnection accepted (.contentProcessed), NOT bytes the
                    // Android side stored — so this can hit 100 while data is still in flight. Cap at 99
                    // until the DONE reply lands; the `.done` tile (100%) is set only after finish() OKs.
                    let pct = totalBytes > 0 ? Int((Double(sentBytes) / Double(totalBytes) * 100).rounded()) : 99
                    setTile(.receiving(percent: min(pct, 99)))
                }
                let hex = digest.finalize().map { String(format: "%02x", $0) }.joined()
                DiagLog.log("file sent index=\(i) size=\(file.size) sha256=\(hex)")
            }
            try await s.finish()
            guard attemptIsActive(attempt) else { return }
            DiagLog.log("done ok sent=\(staged.count) skipped=\(skipped)")
            succeeded = true
            // Show the ring at 100% for a moment before the completed screen (it used to jump 99 → tick).
            setTile(.done)
            try? await Task.sleep(nanoseconds: 600_000_000)
        } catch {
            DiagLog.log("done err cancelled=\(cancelRequested) \(error.localizedDescription)")
            if generation == attempt { setTile(cancelRequested ? .canceled : .disconnected) }
        }
    }
}

/// StagedPickerFile — imports a PhotosPicker selection AS A FILE ON DISK rather than a Data blob in
/// RAM (the C2 fix). Transferable's `FileRepresentation` hands the importing closure a system temp URL
/// (`received.file`) which we copy disk-to-disk, so a multi-GB video never occupies the App Clip's
/// small memory budget — that buffering is what risked jetsam.
/// USED BY: ClipSendCoordinator.startSending's staging loop. There is deliberately no whole-Data
/// fallback: an item without a file representation is skipped and reported without risking jetsam.
/// STATUS: API shape was compile-verified on CI before this cleanup; asset coverage is device-UNVERIFIED.
private struct StagedPickerFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .item) { staged in
            SentTransferredFile(staged.url)
        } importing: { received in
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(received.file.pathExtension)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: received.file, to: dest)
            return StagedPickerFile(url: dest)
        }
    }
}

/// Byte size of a file on disk, or nil if it can't be read.
private func fileSize(at url: URL) -> Int64? {
    let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
    return (attrs?[.size] as? NSNumber)?.int64Value
}

/// Metadata of a photo staged to a temp file before the hotspot join (bytes stay on disk).
private struct StagedFile {
    let url: URL
    let size: Int64
    let ext: String
    let mime: String
}

/// ClipSendRootView — hosts the coordinator + the PhotosPicker; the view ClipApp routes `.launched` to.
/// The O+ `OShareSendScreen` renders `coord.state`; "Choose photos" opens the system PhotosPicker, whose
/// selection is fed back into the coordinator.
struct ClipSendRootView: View {
    let invocation: Invocation
    let autoPickOnAppear: Bool
    @StateObject private var coord: ClipSendCoordinator
    @State private var picks: [PhotosPickerItem] = []
    @State private var showPicker = false

    init(invocation: Invocation, offersInstall: Bool = true, autoPickOnAppear: Bool = false) {
        self.invocation = invocation
        self.autoPickOnAppear = autoPickOnAppear
        _coord = StateObject(wrappedValue: ClipSendCoordinator(invocation: invocation, offersInstall: offersInstall))
    }

    var body: some View {
        OShareSendScreen(state: coord.state,
                         onChoosePhotos: { showPicker = true },
                         onStartSending: { Task { await coord.startSending() } },
                         onCancel: { coord.cancel() },
                         onRetry: { Task { await coord.startSending() } })
            .photosPicker(isPresented: $showPicker, selection: $picks, matching: .any(of: [.images, .videos]))
            .onChange(of: picks) { newPicks in coord.picked(newPicks) }
            .onAppear { if autoPickOnAppear { showPicker = true } }
    }
}

// ReceiveCoordinator.swift — ClipDrop SharedCore (docs/PLAN_NFC_RECEIVE_STEPS.md R2/R6 · PROTOCOL.md Limits)
//
// WHAT: drives the iPhone RECEIVE flow (mode=send). Consumes a transport-agnostic `ReceiveByteSource`
// (v0-shaped: HELLO summary → per file META+chunks → DONE), ENFORCES the PROTOCOL.md Limits (≤64 KiB
// control, 0..4 GiB size, ≤10000 files, monotonic index, consistent count, DONE only if count files
// arrived, 255-byte sanitized names) so the iPhone is never the lax side, writes each file atomically via
// `AppGroupStore` (temp→rename; a truncated file leaves NO real file), and EMITS `OShareReceiveScreenState`
// so `OShareReceiveScreen` renders it. WHY here: same module as both targets; real transport (R3) is gated
// on D-NFC1. Invocation routes now use `NetworkReceiveByteSource`; tests and previews use
// `FakeByteSource`. R6: every phase logs via DiagLog (endpoint
// imelog/clipdrop-appclip), flushed at the end. STATUS: compile-UNVERIFIED (no Mac); behaviour proven only
// by unit tests against a temp-dir store + FakeByteSource.
import Foundation
import Combine
import UIKit

enum ReceiveError: Error, Equatable {
    case badCount, badSize, badIndex, chunkWithoutStart, endWithoutStart, overrun, truncated
    case doneCountMismatch, cancelled
}

@MainActor
final class ReceiveCoordinator: ObservableObject {
    @Published var state: OShareReceiveScreenState
    /// Small thumbnails of the first 3 received photos for the page's strip above the halo and the
    /// banner (approved design 2026-12-08). Made from the committed file with ImageIO off the main thread;
    /// a failure only leaves a grey slot and never affects the receive.
    @Published var thumbnails: [UIImage] = []
    /// True once iOS reported the Files save succeeded (export picker callback). Drives the after-save guide
    /// and hides the banner's Save pill (saving flow, 2026-12-09).
    @Published var savedToFiles = false

    /// The committed files of this session, in receive order — what the clip's Save hands to the share sheet.
    /// Handed to the Files export screen as copies, so the originals stay for the full app.
    var receivedFileURLs: [URL] {
        guard let store else { return [] }
        let dir = store.filesDir(sessionID)
        return committed.map { dir.appendingPathComponent($0.name) }
    }
    /// True when the Files screen closed but iOS did not confirm the copy (it reported "cancelled"), so the clip
    /// shows the honest hint instead of "Saved" (user choice 2026-12-09).
    @Published var saveUnconfirmed = false
    func markSaveUnconfirmed() {
        DiagLog.log("receive save unconfirmed (iOS reported cancelled) files=\(committed.count)")
        if !savedToFiles { saveUnconfirmed = true }
    }
    func markSaved(copies: Int) {
        DiagLog.log("receive saved copies=\(copies) files=\(committed.count)")
        // Apple (documentPicker(_:didPickDocumentAt:)): the URL "refers to the new copy … at the selected
        // destination … passed only to indicate success". The count need not match the files: hand run
        // 48314083219 got copies=1 while Files held all 3, and the old copies>=count check hid the guide.
        savedToFiles = true
        saveUnconfirmed = false
    }

    static let maxControlFrame = 65536
    static let maxFileSize: Int64 = 4 << 30    // 4 GiB (PROTOCOL.md Limits)
    static let maxFiles = 10000

    private let store: AppGroupStore?
    private let sessionID: String
    private let source: ReceiveByteSource
    private let senderName: String
    private let totalBytes: Int64
    private let offeredCount: Int

    private var committed: [ReceivedFileMeta] = []
    private var expectedCount: Int?
    private var receivedBytes: Int64 = 0
    private var writer: ReceiveFileWriter?
    private var currentMeta: IncomingFileMeta?
    private var currentReceived: Int64 = 0
    private var doneSeen = false
    private var doneValidated = false
    private var cancelRequested = false
    private var hasStarted = false

    init(senderName: String, source: ReceiveByteSource, offer: OShareReceiveScreenState.Offer,
         store: AppGroupStore? = AppGroupStore.container(), sessionID: String = UUID().uuidString) {
        self.senderName = senderName; self.source = source
        self.store = store; self.sessionID = sessionID
        self.totalBytes = offer.totalBytes
        self.offeredCount = offer.count
        // senderTile — the ONE incoming device, in the panel's "other" list; its transfer state is the ring.
        let tile = OShareDeviceTileState(id: "sender", name: senderName, glyphAsset: "icon_mobile")
        let panel = OSharePanelViewState(title: OShareStrings.panelTitle,
                                         localDeviceName: "iPhone", localDeviceModel: "iPhone",
                                         panel: .deviceList(my: [], other: [tile]))
        state = OShareReceiveScreenState(panel: panel, offer: offer, transfer: .idle)
    }

    /// Convenience for previews / manual wiring until the real transport (R3) lands: two demo files.
    static func demo() -> ReceiveCoordinator {
        let f0 = FakeByteSource.File(meta: .init(name: "IMG_0001.jpg", mime: "image/jpeg", size: 4,
                                                 index: 0, count: 2), data: Data([1, 2, 3, 4]))
        let f1 = FakeByteSource.File(meta: .init(name: "IMG_0002.jpg", mime: "image/jpeg", size: 3,
                                                 index: 1, count: 2), data: Data([5, 6, 7]))
        let src = FakeByteSource(sender: "Pixel 8", files: [f0, f1])
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel 8", firstFile: "IMG_0001.jpg",
                                                   count: 2, totalBytes: 7, kind: .photos)
        return ReceiveCoordinator(senderName: "Pixel 8", source: src, offer: offer)
    }

    /// Build from a mode=send invocation. The full app dials Android directly; the App Clip injects
    /// AppClipReverseConnector because Apple blocks App Clip local-network client sockets.
    static func forInvocation(_ inv: Invocation,
                              connectionProviderFactory: (() -> SendConnectionProvider)? = nil) -> ReceiveCoordinator {
        // firstFile "" = unknown: the link carries only count + bytes; names arrive after Accept, so the
        // dialog uses the no-name wording instead of a "file" placeholder.
        let offer = OShareReceiveScreenState.Offer(sender: inv.name, firstFile: "",
                                                   count: inv.incomingCount ?? 0, totalBytes: inv.incomingBytes ?? 0,
                                                   kind: inv.incomingKind)
        let factory = connectionProviderFactory
            ?? { OutboundSendConnectionProvider(host: inv.host, port: inv.port) }
        return ReceiveCoordinator(senderName: inv.name,
                                  source: NetworkReceiveByteSource(invocation: inv,
                                                                   connectionProviderFactory: factory),
                                  offer: offer)
    }

    // — user actions (wired from OShareReceiveScreen) —
    func decline() {
        cancelRequested = true
        source.cancel()
        DiagLog.log("receive declined"); state.offer = nil; setTransfer(.canceled)
    }
    func requestCancel() { state.showCancelConfirm = true }
    func dismissCancel() { state.showCancelConfirm = false }
    /// Cancel must stop the transfer NOW, not at the next file start: cancelling the receive task fires
    /// NetworkReceiveByteSource's onCancel, which closes the socket, so a pending read ends at once.
    func confirmCancel() {
        state.showCancelConfirm = false; cancelRequested = true; setTransfer(.canceling)
        DiagLog.log("receive cancel confirmed")
        receiveTask?.cancel()
        source.cancel()
    }
    /// Accept from the UI: runs `accept()` in a task we keep, so Cancel can end it (Codex plan review P1-6).
    func startAccept() {
        guard receiveTask == nil, !hasStarted, !cancelRequested else { return }
        receiveTask = Task { await accept() }
    }
    /// True while a transfer is under way (Cancel shown, back asks to cancel).
    var isActive: Bool {
        switch state.transfer {
        case .pending, .connecting, .receiving: return true
        default: return false
        }
    }
    private var receiveTask: Task<Void, Never>?

    /// Purpose: owns exactly one receive attempt and its terminal cleanup, including consumer-side failures.
    /// Invocation: Accept via startAccept; tests can await the same entry point directly.
    /// Contract: missing storage consumes no events; every exit closes the source. Manifest failures stop
    /// iteration before final OK, and cancellation cannot turn a validated DONE into a false success.
    /// Verification: ReceiveReliabilityTests exercises single-use, storage failures and producer teardown.
    func accept() async {
        guard !hasStarted, !cancelRequested else { return }
        hasStarted = true
        defer { source.cancel(); receiveTask = nil }
        state.offer = nil
        setTransfer(.connecting)
        DiagLog.log("receive accepted total=\(totalBytes)")
        guard let store else {
            setTransfer(.disconnected)
            DiagLog.log("receive unavailable: App Group container is not provisioned")
            DiagLog.flush()
            return
        }
        do { try store.createSession(sessionID) } catch {
            setTransfer(.disconnected)
            DiagLog.log("session dir failed \(error)")
            DiagLog.flush()
            return
        }
        defer {
            writer?.discard(); writer = nil
            setTransfer(doneSeen ? .done : (cancelRequested ? .canceled : .disconnected))
            DiagLog.log("receive ended committed=\(committed.count) done=\(doneSeen)")
            DiagLog.flush()
        }
        do {
            for try await ev in source.events() {
                try Task.checkCancellation()
                if cancelRequested { throw ReceiveError.cancelled }
                try await handle(ev)
            }
            try Task.checkCancellation()
            if cancelRequested { throw ReceiveError.cancelled }
            doneSeen = doneValidated
            if doneSeen { setTransfer(.done) }
        } catch {
            DiagLog.log("receive error \(error)")
        }
    }

    /// Purpose: validates ordered events and commits each file plus its handoff manifest off-main.
    /// Invocation: the single accept loop awaits handling before requesting another network event.
    /// Contract: no read-ahead; committed bytes survive failure, and DONE is valid only after the final
    /// manifest write and cancellation check. Cancellation during a file commit waits for that commit.
    /// Verification: storage failure, acknowledgment ordering and off-main writer regression tests.
    private func handle(_ ev: ReceiveEvent) async throws {
        switch ev {
        case .hello:
            break   // summary is already in the offer
        case .fileStart(let m):
            if cancelRequested { throw ReceiveError.cancelled }
            guard m.count > 0, m.count <= Self.maxFiles else { throw ReceiveError.badCount }
            if offeredCount > 0 { guard m.count == offeredCount else { throw ReceiveError.badCount } }
            if let c = expectedCount { guard c == m.count else { throw ReceiveError.badCount } }
            else { expectedCount = m.count }
            guard m.size >= 0, m.size <= Self.maxFileSize else { throw ReceiveError.badSize }
            guard m.index >= 0, m.index < m.count, m.index == committed.count else { throw ReceiveError.badIndex }
            currentMeta = m; currentReceived = 0
            writer = try store?.makeFileWriter(session: sessionID)
        case .fileChunk(let d):
            guard let m = currentMeta else { throw ReceiveError.chunkWithoutStart }
            currentReceived += Int64(d.count)
            guard currentReceived <= m.size else { throw ReceiveError.overrun }
            try writer?.append(d)
            receivedBytes += Int64(d.count)
            updateProgress()
        case .fileEnd:
            guard let m = currentMeta else { throw ReceiveError.endWithoutStart }
            guard currentReceived == m.size else { writer?.discard(); writer = nil; throw ReceiveError.truncated }
            // Publish the file and manifest from snapshots on the serial storage queue. Cancellation
            // may close the socket while this is running, but cannot interrupt a completed-file commit.
            let store = self.store, sessionID = self.sessionID, senderName = self.senderName
            let fileWriter = writer, priorFiles = committed
            let name = try await ReceiveStorageIO.perform {
                let existing = store?.existingNames(session: sessionID) ?? Set(priorFiles.map { $0.name })
                let name = try fileWriter?.commit(suggestedName: m.name, existing: existing)
                    ?? AppGroupStore.sanitize(m.name, existing: existing)
                let files = priorFiles + [ReceivedFileMeta(name: name, mime: m.mime, size: m.size, index: m.index)]
                try store?.writeManifest(session: sessionID,
                                         ReceiveManifest(sender: senderName, date: Date(), files: files))
                return name
            }
            writer = nil
            committed.append(ReceivedFileMeta(name: name, mime: m.mime, size: m.size, index: m.index))
            currentMeta = nil
            DiagLog.log("file committed index=\(m.index) size=\(m.size)")
            if !cancelRequested { updateProgress() }
            if m.mime.hasPrefix("image/"), thumbnails.count < 3, let store {
                let url = store.filesDir(sessionID).appendingPathComponent(name)
                Task { [weak self] in
                    let img = await Task.detached(priority: .utility) { FlowThumbnail.make(fileURL: url) }.value
                    guard let self, let img, self.thumbnails.count < 3 else { return }
                    self.thumbnails.append(img)
                }
            }
        case .done:
            guard currentMeta == nil else { throw ReceiveError.truncated }
            guard committed.count == (expectedCount ?? committed.count) else { throw ReceiveError.doneCountMismatch }
            if offeredCount > 0 { guard committed.count == offeredCount else { throw ReceiveError.doneCountMismatch } }
            if totalBytes > 0 { guard receivedBytes == totalBytes else { throw ReceiveError.truncated } }
            try await writeManifest()
            try Task.checkCancellation()
            if cancelRequested { throw ReceiveError.cancelled }
            // The real types decide the complete label ("3 files received" when one is a .bin), not the link.
            state.itemKind = FlowItemKind.of(mimes: committed.map { $0.mime })
            DiagLog.log("receive kind=\(state.itemKind.rawValue) files=\(committed.count)")
            doneValidated = true
        }
    }

    private func writeManifest() async throws {
        guard let store = store else { return }
        let sessionID = self.sessionID
        let manifest = ReceiveManifest(sender: senderName, date: Date(), files: committed)
        try await ReceiveStorageIO.perform { try store.writeManifest(session: sessionID, manifest) }
    }
    private func updateProgress() {
        let pct = totalBytes > 0 ? Int((Double(receivedBytes) / Double(totalBytes) * 100).rounded()) : 0
        // Cap at 99 like the send side: "100% received" must mean DONE was validated and the final OK
        // sent (the `.done` state), never just "all bytes arrived" (Codex plan review P1-3).
        setTransfer(.receiving(percent: min(max(pct, 0), 99)))
    }
    /// One producer for both the screen's `transfer` and the sender tile's ring (kept in sync).
    private func setTransfer(_ t: OShareTransferState) {
        state.transfer = t
        if case .deviceList(let my, var other) = state.panel.panel, !other.isEmpty {
            other[0].transfer = t
            state.panel.panel = .deviceList(my: my, other: other)
        }
    }
}

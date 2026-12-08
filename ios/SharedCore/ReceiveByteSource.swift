// ReceiveByteSource.swift — ClipDrop SharedCore (docs/PLAN_NFC_RECEIVE_STEPS.md R2)
//
// WHAT: the transport-agnostic byte source the ReceiveCoordinator consumes. Its event stream is shaped
// EXACTLY like PROTOCOL.md v0 (HELLO summary → per file: META then raw chunks → DONE) so the eventual real
// transport drops in behind this same protocol without touching the coordinator, store, or UI. Production
// invocation routes use `NetworkReceiveByteSource`; tests/previews use `FakeByteSource`, and the explicit
// unavailable source remains for fail-closed regression coverage. STATUS: compile-UNVERIFIED (no Mac).
import Foundation

/// One incoming file's declared metadata (PROTOCOL.md v0 META fields).
struct IncomingFileMeta: Equatable {
    var name: String
    var mime: String
    var size: Int64
    var index: Int
    var count: Int
}

/// Ordered events mirroring the v0 wire: optional HELLO summary, then per-file (start, chunk*, end), DONE.
enum ReceiveEvent: Equatable {
    case hello(sender: String, count: Int?, bytes: Int64?)
    case fileStart(IncomingFileMeta)
    case fileChunk(Data)
    case fileEnd
    case done
}

@MainActor
protocol ReceiveByteSource {
    /// Async stream of `ReceiveEvent`. Throwing/ending WITHOUT a `.done` means the transfer aborted
    /// (the coordinator discards any file in flight — no partial under a real name).
    func events() -> AsyncThrowingStream<ReceiveEvent, Error>
    /// Purpose: explicitly ends producer resources even when the consumer throws outside next().
    /// Invocation: ReceiveCoordinator's terminal cleanup and confirmed Cancel action.
    /// Contract: idempotent, synchronous on the main actor; does not delete committed files.
    /// Verification: tracking sources test completion, validation failure and cancellation teardown.
    func cancel()
}

extension ReceiveByteSource {
    // In-memory and unavailable sources own no external resources.
    func cancel() {}
}

enum ReceiveByteSourceError: Error, Equatable {
    case transportUnavailable
}

/**
 A fail-closed test seam for proving an unavailable transport cannot report success.

 It throws before yielding any protocol event, so an offer can never report success without real
 bytes. The receive UI maps that abort to its existing visible Disconnected state.
 */
struct UnavailableByteSource: ReceiveByteSource {
    func events() -> AsyncThrowingStream<ReceiveEvent, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: ReceiveByteSourceError.transportUnavailable)
        }
    }
}

/// FakeByteSource — an in-memory ReceiveByteSource for R2 testing/preview until the real transport (R3)
/// lands. Streams the provided complete files, then optionally a truncated trailing file (fileStart with a
/// size larger than the bytes it actually yields, then the stream ends) to prove the truncation path leaves
/// no partial file. NOTE: emits `.done` only when there is no truncated tail (a real truncation never DONEs).
struct FakeByteSource: ReceiveByteSource {
    struct File: Equatable { var meta: IncomingFileMeta; var data: Data }
    let sender: String
    let files: [File]                 // complete files, streamed whole
    let truncatedTail: IncomingFileMeta?   // if set: streamed with only `partialBytes`, no fileEnd/done
    let partialBytes: Int

    init(sender: String, files: [File], truncatedTail: IncomingFileMeta? = nil, partialBytes: Int = 0) {
        self.sender = sender; self.files = files
        self.truncatedTail = truncatedTail; self.partialBytes = partialBytes
    }

    func events() -> AsyncThrowingStream<ReceiveEvent, Error> {
        AsyncThrowingStream { continuation in
            let totalCount = files.count + (truncatedTail == nil ? 0 : 1)
            let totalBytes = files.reduce(Int64(0)) { $0 + $1.meta.size }
            continuation.yield(.hello(sender: sender, count: totalCount, bytes: totalBytes))
            for f in files {
                continuation.yield(.fileStart(f.meta))
                if !f.data.isEmpty { continuation.yield(.fileChunk(f.data)) }
                continuation.yield(.fileEnd)
            }
            if let tail = truncatedTail {
                continuation.yield(.fileStart(tail))
                continuation.yield(.fileChunk(Data(repeating: 0x41, count: partialBytes)))
                continuation.finish()          // aborted mid-file — no fileEnd, no done
            } else {
                continuation.yield(.done)
                continuation.finish()
            }
        }
    }
}

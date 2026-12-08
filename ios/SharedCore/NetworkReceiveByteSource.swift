import Foundation
import Network

///
/// Purpose: the real protocol-v0 byte source for Android-to-iPhone transfers (`mode=send`).
/// Invocation: ReceiveCoordinator creates it from the universal-link invocation after the user taps Accept.
/// Contract: joins the one-shot hotspot, obtains either a direct full-app socket or authenticated App Clip
/// reverse socket, performs HI/OK, bounds every control frame before allocation, streams raw file bytes in
/// 64 KiB chunks, sends final OK only after DONE, and cancels all network state on termination.
/// Verification: source/static only on this host; Xcode compile and signed-device transfer are unverified.
///
@MainActor
final class NetworkReceiveByteSource: ReceiveByteSource {
    let invocation: Invocation
    let connectionProviderFactory: () -> SendConnectionProvider
    private var run: V0ReceiveRun?
    private var cancelled = false

    init(invocation: Invocation, connectionProviderFactory: @escaping () -> SendConnectionProvider) {
        self.invocation = invocation
        self.connectionProviderFactory = connectionProviderFactory
    }

    func events() -> AsyncThrowingStream<ReceiveEvent, Error> {
        guard !cancelled, run == nil else {
            return AsyncThrowingStream { $0.finish(throwing: CancellationError()) }
        }
        let run = V0ReceiveRun(invocation: invocation, provider: connectionProviderFactory())
        self.run = run
        return AsyncThrowingStream(unfolding: {
            try await withTaskCancellationHandler {
                try await run.nextEvent()
            } onCancel: {
                Task { @MainActor in run.cancel() }
            }
        })
    }

    /// Purpose: closes the producer on consumer-side errors as well as network errors.
    /// Invocation: ReceiveCoordinator's explicit terminal cleanup and confirmed cancel.
    /// Contract: single-use source; repeated teardown is harmless and preserves received files.
    /// Verification: coordinator tracking-source and receive completion regressions.
    func cancel() {
        guard !cancelled else { return }
        cancelled = true
        run?.cancel()
        run = nil
    }
}

enum NetworkReceiveError: Error {
    case connection(String), oversizedControl, rejected(String), malformedMetadata, unsupportedSize
}

/// Purpose: serialize terminal `NWConnection` state callbacks for the async connection-start bridge.
/// Invocation: `V0ReceiveRun.start(_:)` submits every ready, failed, or cancelled callback here.
/// Contract: the first terminal callback owns the continuation; later callbacks are ignored under `NSLock`.
/// Verification: Xcode 16.4 CI compilation and runtime connection transitions remain to be exercised.
private final class ConnectionStartGate: @unchecked Sendable {
    private let lock = NSLock()
    private var didResume = false

    func resumeOnce(_ body: () -> Void) {
        lock.lock()
        guard !didResume else { lock.unlock(); return }
        didResume = true
        lock.unlock()
        body()
    }
}

private struct V0WireMeta: Decodable {
    let v: Int
    let name: String
    let mime: String?
    let size: Int64
    let index: Int
    let count: Int
}

@MainActor
private final class V0ReceiveRun {
    // Purpose: owns one connection and only the hotspot configuration this attempt successfully joined.
    // Invocation: the source's pull iterator and explicit cancel route.
    // Contract: all terminal paths cancel the provider once, close any socket, and remove an owned join;
    // a late join/acquire callback is rechecked before it can begin more network work.
    // Verification: existing simulator peer scenarios plus coordinator cancellation regressions.
    private enum Phase {
        case idle, metadata, bytes(IncomingFileMeta, Int64), fileEnd, acknowledgeDone, finished
    }
    private let invocation: Invocation
    private let provider: SendConnectionProvider
    private var connection: NWConnection?
    private var phase: Phase = .idle
    private var cancelled = false
    private var providerCancelled = false
    private var joinedHotspot = false

    init(invocation: Invocation, provider: SendConnectionProvider) {
        self.invocation = invocation
        self.provider = provider
    }

    /// Pull exactly one event. The unfolding stream calls this only when its consumer asks for the
    /// next value, so file chunks cannot outrun disk writes and accumulate unbounded memory.
    func nextEvent() async throws -> ReceiveEvent? {
        do { return try await step() }
        catch { cancel(); throw error }
    }

    private func step() async throws -> ReceiveEvent? {
        try checkActive()
        switch phase {
        case .idle:
            guard invocation.mode == .send else { throw NetworkReceiveError.malformedMetadata }
            try await HotspotJoiner.join(ssid: invocation.ssid, pass: invocation.pass)
            joinedHotspot = true
            try checkActive()
            let connection = try await provider.acquire()
            self.connection = connection
            try checkActive()
            try await Self.start(connection)
            try await Self.sendFrame(Data(("HI:" + invocation.code).utf8), on: connection)
            let helloReply = try await Self.readFrame(connection)
            guard helloReply == Data("OK".utf8) else {
                throw NetworkReceiveError.rejected(String(data: helloReply, encoding: .utf8) ?? "invalid reply")
            }
            phase = .metadata
            return .hello(sender: invocation.name, count: invocation.incomingCount,
                          bytes: invocation.incomingBytes)
        case .metadata:
            guard let connection else { throw NetworkReceiveError.connection("missing socket") }
            let length = try await Self.readLength(connection)
            if length == 0 {
                phase = .acknowledgeDone
                return .done
            }
            guard length <= ReceiveCoordinator.maxControlFrame else { throw NetworkReceiveError.oversizedControl }
            let metadata = try await Self.readExact(Int(length), from: connection)
            let meta = try Self.decodeMeta(metadata)
            phase = meta.size == 0 ? .fileEnd : .bytes(meta, meta.size)
            return .fileStart(meta)
        case .bytes(let meta, let remaining):
            guard let connection else { throw NetworkReceiveError.connection("missing socket") }
            let chunk = try await Self.readExact(Int(min(Int64(64 * 1024), remaining)), from: connection)
            let next = remaining - Int64(chunk.count)
            phase = next == 0 ? .fileEnd : .bytes(meta, next)
            return .fileChunk(chunk)
        case .fileEnd:
            phase = .metadata
            return .fileEnd
        case .acknowledgeDone:
            guard let connection else { throw NetworkReceiveError.connection("missing socket") }
            // This step is requested only after ReceiveCoordinator has accepted `.done`; therefore
            // Android cannot see final OK before count/byte validation and atomic commits succeed.
            try await Self.sendFrame(Data("OK".utf8), on: connection)
            phase = .finished
            cancel()
            return nil
        case .finished:
            cancel()
            return nil
        }
    }

    func cancel() {
        cancelled = true
        if !providerCancelled { provider.cancel(); providerCancelled = true }
        connection?.cancel()
        connection = nil
        if joinedHotspot {
            HotspotJoiner.remove(ssid: invocation.ssid)
            joinedHotspot = false
        }
    }

    private func checkActive() throws {
        try Task.checkCancellation()
        if cancelled { throw CancellationError() }
    }

    private static func decodeMeta(_ data: Data) throws -> IncomingFileMeta {
        guard let wire = try? JSONDecoder().decode(V0WireMeta.self, from: data), wire.v == 0 else {
            throw NetworkReceiveError.malformedMetadata
        }
        guard wire.size >= 0, wire.size <= ReceiveCoordinator.maxFileSize else {
            throw NetworkReceiveError.unsupportedSize
        }
        return IncomingFileMeta(name: wire.name, mime: wire.mime ?? "application/octet-stream",
                                size: wire.size, index: wire.index, count: wire.count)
    }

    /// Purpose: bounds establishment with the sender's existing 20-second settle window.
    /// Invocation: after provider acquisition; the connection callback owns exactly one continuation.
    /// Contract: deadline cancellation does not fabricate success; all later callbacks are ignored.
    /// Verification: TransferDeadlineTests checks minimum windows and obsolete timer delivery.
    private static func start(_ connection: NWConnection) async throws {
        let deadline = TransferDeadline(timeout: TransferDeadline.connectionTimeout)
        deadline.arm { connection.cancel() }
        defer { deadline.cancel() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let gate = ConnectionStartGate()
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: gate.resumeOnce {
                    connection.stateUpdateHandler = nil
                    continuation.resume()
                }
                case .failed(let error): gate.resumeOnce {
                    connection.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                }
                case .cancelled:
                    gate.resumeOnce {
                        connection.stateUpdateHandler = nil
                        continuation.resume(throwing: NetworkReceiveError.connection("cancelled"))
                    }
                default: break
                }
            }
            connection.start(queue: .main)
        }
    }

    /// Purpose: prevents an uncompleted control write from retaining the receive attempt indefinitely.
    /// Invocation: HELLO and final OK, with unchanged protocol-v0 framing.
    /// Contract: a 30-second pending-write deadline closes the connection; completion cancels the timer.
    /// Verification: shared deadline regression tests and the simulator's success/failure peer scenarios.
    private static func sendFrame(_ payload: Data, on connection: NWConnection) async throws {
        let deadline = TransferDeadline(timeout: TransferDeadline.inactivityTimeout)
        deadline.arm { connection.cancel() }
        defer { deadline.cancel() }
        var data = Data()
        let length = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: length) { data.append(contentsOf: $0) }
        data.append(payload)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }

    private static func readFrame(_ connection: NWConnection) async throws -> Data {
        let length = try await readLength(connection)
        guard length <= ReceiveCoordinator.maxControlFrame else { throw NetworkReceiveError.oversizedControl }
        return try await readExact(Int(length), from: connection)
    }

    private static func readLength(_ connection: NWConnection) async throws -> UInt32 {
        let data = try await readExact(4, from: connection)
        return data.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    /// Purpose: bounds receive inactivity while retaining exact-length, bounded-memory reads.
    /// Invocation: header, reply, metadata and file-chunk reads.
    /// Contract: each actual nonempty read grants the full protocol 30-second inactivity window;
    /// operation completion invalidates even a timer already dequeued onto the main actor.
    /// Verification: TransferDeadlineTests checks progress resets, cancellation and obsolete callbacks.
    private static func readExact(_ count: Int, from connection: NWConnection) async throws -> Data {
        if count == 0 { return Data() }
        let deadline = TransferDeadline(timeout: TransferDeadline.inactivityTimeout)
        let timedOut: @MainActor () -> Void = {
            DiagLog.log("receive network inactivity timeout")
            connection.cancel()
        }
        deadline.arm(timedOut)
        defer { deadline.cancel() }
        var result = Data(); result.reserveCapacity(count)
        while result.count < count {
            let remaining = count - result.count
            let chunk: Data = try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { data, _, complete, error in
                    if let error { continuation.resume(throwing: error) }
                    else if let data, !data.isEmpty { continuation.resume(returning: data) }
                    else { continuation.resume(throwing: NetworkReceiveError.connection(complete ? "closed" : "empty read")) }
                }
            }
            result.append(chunk)
            deadline.arm(timedOut)
        }
        return result
    }
}

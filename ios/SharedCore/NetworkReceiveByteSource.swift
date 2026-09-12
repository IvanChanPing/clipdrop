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
struct NetworkReceiveByteSource: ReceiveByteSource {
    let invocation: Invocation
    let connectionProviderFactory: () -> SendConnectionProvider

    func events() -> AsyncThrowingStream<ReceiveEvent, Error> {
        let run = V0ReceiveRun(invocation: invocation, provider: connectionProviderFactory())
        return AsyncThrowingStream(unfolding: {
            try await withTaskCancellationHandler {
                try await run.nextEvent()
            } onCancel: {
                Task { @MainActor in run.cancel() }
            }
        })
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
    private enum Phase {
        case idle, metadata, bytes(IncomingFileMeta, Int64), fileEnd, acknowledgeDone, finished
    }
    private let invocation: Invocation
    private let provider: SendConnectionProvider
    private var connection: NWConnection?
    private var phase: Phase = .idle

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
        switch phase {
        case .idle:
            guard invocation.mode == .send else { throw NetworkReceiveError.malformedMetadata }
            try await HotspotJoiner.join(ssid: invocation.ssid, pass: invocation.pass)
            let connection = try await provider.acquire()
            self.connection = connection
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
            return nil
        case .finished:
            cancel()
            return nil
        }
    }

    func cancel() {
        provider.cancel()
        connection?.cancel()
        connection = nil
        HotspotJoiner.remove(ssid: invocation.ssid)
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

    private static func start(_ connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let gate = ConnectionStartGate()
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: gate.resumeOnce { continuation.resume() }
                case .failed(let error): gate.resumeOnce { continuation.resume(throwing: error) }
                case .cancelled:
                    gate.resumeOnce {
                        continuation.resume(throwing: NetworkReceiveError.connection("cancelled"))
                    }
                default: break
                }
            }
            connection.start(queue: .main)
        }
    }

    private static func sendFrame(_ payload: Data, on connection: NWConnection) async throws {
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

    private static func readExact(_ count: Int, from connection: NWConnection) async throws -> Data {
        if count == 0 { return Data() }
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
        }
        return result
    }
}

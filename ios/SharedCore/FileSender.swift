import Foundation
import Network

/// PROTOCOL.md v0 wire sender over NWConnection (clips can't use raw Bonjour/POSIX sockets, but
/// Network framework is allowed). Control frame: [4-byte big-endian length][bytes]; file bytes go
/// raw (unframed) right after that file's META frame. HELLO = ascii("HI:" + code); a 0-length
/// frame = DONE. Both HELLO and DONE get an OK/ERR:* reply frame that MUST be read.
/// TCP (no TLS) for the spike; add TLS-PSK derived from `code` once the plain path is proven.
/// Mac-build-UNVERIFIED.
enum SendError: Error, LocalizedError {
    case timeout
    case rejected(String)          // receiver replied ERR:<reason>
    case protocolViolation
    case closed
    case cancelled

    var errorDescription: String? {
        switch self {
        case .timeout: return "Timed out"
        case .rejected(let reason): return "Receiver rejected: \(reason)"
        case .protocolViolation: return "Unexpected reply from receiver"
        case .closed: return "Connection closed"
        case .cancelled: return "Cancelled"
        }
    }
}

final class FileSender {
    private let conn: NWConnection
    private let code: String
    // One serial queue: stateUpdateHandler, timeout blocks, and cancel delivery are mutually
    // serialized, so the one-shot flags below need no lock.
    private let queue = DispatchQueue(label: "clipdrop.sender")
    /// Set on `queue` by cancel(); lets the connect handler tell a user abort from a timeout (C5).
    private var userCancelled = false

    /// PROTOCOL v0 HELLO-reply timeout. Long because — per docs/DECISIONS.md D-OQ2 (Route 0) — the
    /// Android receiver withholds the HELLO reply until the SECOND NFC tap ("go"). Other replies
    /// (DONE) keep the 30 s default. (N3, docs/PLAN_NFC_RECEIVE_STEPS.md.)
    static let helloReplyTimeout: TimeInterval = 120
    /// Fired once HELLO has been sent and we're blocking on the (deferred) reply — the UI shows the
    /// O+ "Hold near the other device to send" waiting state while the user makes the second tap.
    /// MAY be invoked off the main actor (continuation resumes on the serial queue) — the UI closure
    /// must hop to the main actor itself.
    var onWaitingForSecondTap: (@Sendable () -> Void)?

    /// Primary initializer. The provider owns rendezvous; FileSender owns the supplied connection
    /// from `connect()` through DONE/cancel.
    init(connection: NWConnection, code: String) {
        self.code = code
        self.conn = connection
    }

    /// Installed-full-app compatibility initializer. App Clip callers use an injected reverse provider.
    convenience init(host: String, port: UInt16, code: String) {
        // Pin the route to Wi-Fi: NEHotspotConfiguration success != traffic on that Wi-Fi.
        let params = NWParameters.tcp
        params.requiredInterfaceType = .wifi
        params.prohibitedInterfaceTypes = [.cellular]
        let connection = NWConnection(host: NWEndpoint.Host(host),
                                      port: NWEndpoint.Port(integerLiteral: port),
                                      using: params)
        self.init(connection: connection, code: code)
    }

    /// One-shot connect: resumes exactly once, on .ready/.failed/.cancelled/timeout. .waiting is
    /// transient (the post-hotspot-join settle: .preparing -> .waiting -> .ready) — log, keep waiting.
    func connect(timeout: TimeInterval = 20) async throws {
        final class Once: @unchecked Sendable { var done = false }  // all access on the serial `queue`
        let once = Once()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.stateUpdateHandler = { [weak conn, weak self] state in
                switch state {
                case .ready:
                    guard !once.done else { return }
                    once.done = true
                    conn?.stateUpdateHandler = nil   // drop the continuation capture
                    DiagLog.log("connect ready")
                    cont.resume()
                case .failed(let e):
                    guard !once.done else { return }
                    once.done = true
                    conn?.stateUpdateHandler = nil
                    DiagLog.log("connect failed \(String(describing: e))")
                    cont.resume(throwing: e)
                case .cancelled:                     // our timeout OR a user cancel (C5)
                    guard !once.done else { return }
                    once.done = true
                    conn?.stateUpdateHandler = nil
                    let userAbort = self?.userCancelled ?? false
                    DiagLog.log("connect ended cancelled userAbort=\(userAbort)")
                    cont.resume(throwing: userAbort ? SendError.cancelled : SendError.timeout)
                case .waiting(let e):
                    DiagLog.log("connect waiting \(String(describing: e))")
                default:
                    break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) { [weak conn] in
                if !once.done { conn?.cancel() }     // delivers .cancelled on the same serial queue
            }
        }
        try await rawSend(Data(("HI:" + code).utf8))
        // Route 0 (docs/DECISIONS.md D-OQ2): the receiver may hold the HELLO reply until the second
        // tap. Surface the waiting state and wait up to helloReplyTimeout instead of the 30 s default.
        onWaitingForSecondTap?()
        DiagLog.log("hello sent, awaiting second-tap go (timeout \(Int(Self.helloReplyTimeout))s)")
        try await awaitReply(timeout: Self.helloReplyTimeout)   // HELLO reply: OK or ERR:badcode
        DiagLog.log("hello ok")
    }

    /// Per-file META control frame (PROTOCOL.md v0). Exactly `size` raw bytes must follow via sendRaw.
    func sendMeta(name: String, mime: String, size: Int64, index: Int, count: Int) async throws {
        let meta: [String: Any] = ["v": 0, "name": name, "mime": mime, "size": size,
                                   "index": index, "count": count]
        try await rawSend(try JSONSerialization.data(withJSONObject: meta))
    }

    /// Raw (unframed) file bytes — a chunk of the `size` bytes announced by the last META.
    func sendRaw(_ chunk: Data) async throws { try await sendData(chunk) }

    func finish() async throws {
        try await rawSend(Data())          // 0-length frame = DONE
        try await awaitReply()             // DONE reply: OK (all saved) or ERR:<reason>
        DiagLog.log("done ok")
        conn.cancel()
    }

    /// User-initiated abort (the Cancel action in the O+-derived sending screen).
    /// Cancelling the NWConnection makes the in-flight send/receive continuation fail, which unwinds
    /// the send loop. Per PROTOCOL.md this is per-file atomic: files the receiver already stored stay,
    /// the partially-written one is discarded — there is no session rollback.
    func cancel() {
        DiagLog.log("send cancelled by user")
        queue.async { self.userCancelled = true }   // read on the serial queue by the connect handler
        conn.cancel()
    }

    private func rawSend(_ payload: Data) async throws {
        var frame = Data()
        var len = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: &len) { frame.append(contentsOf: $0) }
        frame.append(payload)
        try await sendData(frame)
    }

    /// Per-send stall watchdog (C3): if a chunk/frame send doesn't complete in `timeout` (receiver
    /// stalled or a backpressure hang), cancel the connection so the send unwinds instead of hanging.
    private func sendData(_ data: Data, timeout: TimeInterval = 30) async throws {
        let killer = DispatchWorkItem { [weak conn] in conn?.cancel() }
        queue.asyncAfter(deadline: .now() + timeout, execute: killer)
        defer { killer.cancel() }
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: data, completion: .contentProcessed { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            })
        }
    }

    /// Read exactly n bytes (loops across TCP segment boundaries).
    private func receiveExact(_ n: Int) async throws -> Data {
        var buf = Data()
        while buf.count < n {
            let need = n - buf.count
            let part: Data = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
                conn.receive(minimumIncompleteLength: 1, maximumLength: need) { data, _, isComplete, error in
                    if let error { cont.resume(throwing: error); return }
                    if let data, !data.isEmpty { cont.resume(returning: data); return }
                    cont.resume(throwing: isComplete ? SendError.closed : SendError.protocolViolation)
                }
            }
            buf.append(part)
        }
        return buf
    }

    /// Read one control frame: [4-byte big-endian length][payload], length capped at 64 KiB.
    private func receiveFrame() async throws -> Data {
        let header = try await receiveExact(4)
        let n = header.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard n <= 65536 else { throw SendError.protocolViolation }
        return try await receiveExact(Int(n))
    }

    /// Read a reply frame and require "OK"; "ERR:<reason>" throws .rejected. Cancels on timeout.
    private func awaitReply(timeout: TimeInterval = 30) async throws {
        let killer = DispatchWorkItem { [weak conn] in conn?.cancel() }
        queue.asyncAfter(deadline: .now() + timeout, execute: killer)
        defer { killer.cancel() }
        let payload = try await receiveFrame()
        guard let text = String(data: payload, encoding: .utf8) else {
            throw SendError.protocolViolation
        }
        if text == "OK" { return }
        if text.hasPrefix("ERR:") {
            let reason = String(text.dropFirst(4))
            DiagLog.log("receiver returned an authenticated error category")
            throw SendError.rejected(reason)
        }
        DiagLog.log("protocol violation unexpected reply")
        throw SendError.protocolViolation
    }
}

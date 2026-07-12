import Foundation
import Network

/// Minimal wire sender over NWConnection (clips can't use raw Bonjour/POSIX sockets, but
/// Network framework is allowed). Framing: [4-byte big-endian length][bytes].
/// First frame is HELLO = ascii("HI:" + code). Then one frame per photo. Then a 0-length frame = DONE.
/// TCP (no TLS) for the spike; add TLS-PSK derived from `code` once the plain path is proven.
/// Mac-build-UNVERIFIED.
final class FileSender {
    private let conn: NWConnection
    private let code: String

    init(host: String, port: UInt16, code: String) {
        self.code = code
        self.conn = NWConnection(host: NWEndpoint.Host(host),
                                 port: NWEndpoint.Port(rawValue: port)!,
                                 using: .tcp)
    }

    func connect() async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready: cont.resume()
                case .failed(let e), .waiting(let e): cont.resume(throwing: e)
                default: break
                }
            }
            conn.start(queue: .global(qos: .userInitiated))
        }
        try await rawSend(Data(("HI:" + code).utf8))
    }

    func sendFrame(_ payload: Data) async throws { try await rawSend(payload) }

    func finish() async throws {
        try await rawSend(Data())          // 0-length frame = DONE
        conn.cancel()
    }

    private func rawSend(_ payload: Data) async throws {
        var frame = Data()
        var len = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: &len) { frame.append(contentsOf: $0) }
        frame.append(payload)
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: frame, completion: .contentProcessed { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            })
        }
    }
}

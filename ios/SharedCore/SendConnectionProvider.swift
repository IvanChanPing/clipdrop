import Foundation
import Network

/// SendConnectionProvider — owns rendezvous/connection establishment separately from file framing.
/// `ClipSendCoordinator` asks one provider for a single unstarted `NWConnection`; `FileSender` then
/// starts and owns that connection for HELLO/META/DATA/DONE. The split exists because the full app may
/// dial Android directly, while the App Clip production route must accept Android's reverse connection.
/// The reverse route is compile-only until a signed App Clip passes the listener/WebKit device gate.
enum SendConnectionStatus: Equatable {
    case preparing
    case listenerReady(port: UInt16)
    case bootstrapSent
    case awaitingAndroid
    case accepted
}

@MainActor
protocol SendConnectionProvider: AnyObject {
    var onStatus: ((SendConnectionStatus) -> Void)? { get set }
    func acquire() async throws -> NWConnection
    func cancel()
}

/// Installed-full-app compatibility provider. App Clip code must not use this provider because an
/// outbound private-address connection is subject to local-network privacy.
final class OutboundSendConnectionProvider: SendConnectionProvider {
    var onStatus: ((SendConnectionStatus) -> Void)?

    private let host: String
    private let port: UInt16
    private var connection: NWConnection?

    init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }

    func acquire() async throws -> NWConnection {
        onStatus?(.preparing)
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .wifi
        parameters.prohibitedInterfaceTypes = [.cellular]
        let result = NWConnection(host: NWEndpoint.Host(host),
                                  port: NWEndpoint.Port(integerLiteral: port),
                                  using: parameters)
        connection = result
        return result
    }

    func cancel() {
        connection?.cancel()
        connection = nil
    }
}

/// ReverseBootstrapRequest — contract-independent input to the App Clip reverse connector.
/// The future authenticated BLE controller supplies the exact candidate endpoints and creates the
/// opaque encrypted request body only after the listener's actual port is known. This type deliberately
/// does not know session IDs, tokens, keys, or cipher layout, so transport code cannot invent them.
struct ReverseBootstrapRequest {
    enum ValidationError: Error, LocalizedError {
        case noCandidates
        case tooManyCandidates
        case invalidCandidate
        case invalidBody

        var errorDescription: String? {
            switch self {
            case .noCandidates: return "No Android bootstrap address was provided"
            case .tooManyCandidates: return "Too many Android bootstrap addresses were provided"
            case .invalidCandidate: return "An Android bootstrap address is invalid"
            case .invalidBody: return "The authenticated bootstrap body is invalid"
            }
        }
    }

    let candidates: [URL]
    let expectedPath: String
    let expectedStatusCode: Int
    let bodyForListenerPort: (UInt16) throws -> Data

    init(candidates: [URL],
         expectedPath: String,
         expectedStatusCode: Int = 202,
         bodyForListenerPort: @escaping (UInt16) throws -> Data) throws {
        guard !candidates.isEmpty else { throw ValidationError.noCandidates }
        guard candidates.count <= 4 else { throw ValidationError.tooManyCandidates }
        guard expectedPath.hasPrefix("/"), expectedPath.count <= 128,
              expectedStatusCode == 202 else {
            throw ValidationError.invalidCandidate
        }
        for url in candidates {
            guard url.scheme?.lowercased() == "http",
                  let host = url.host, Self.isPrivateIPv4Literal(host),
                  let port = url.port, (1...65_535).contains(port),
                  url.path == expectedPath,
                  url.user == nil, url.password == nil,
                  url.query == nil, url.fragment == nil else {
                throw ValidationError.invalidCandidate
            }
        }
        self.candidates = candidates
        self.expectedPath = expectedPath
        self.expectedStatusCode = expectedStatusCode
        self.bodyForListenerPort = bodyForListenerPort
    }

    /// HOT-0A currently qualifies RFC1918 IPv4 only. Hostnames, public addresses, loopback,
    /// link-local, and IPv6 remain rejected until the signed matrix freezes another safe class.
    private static func isPrivateIPv4Literal(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        let bytes = parts.compactMap { part -> UInt8? in
            guard !part.isEmpty, part.allSatisfy(\.isNumber), let value = UInt8(part),
                  String(value) == part else { return nil }
            return value
        }
        guard bytes.count == 4 else { return false }
        return bytes[0] == 10
            || (bytes[0] == 172 && (16...31).contains(bytes[1]))
            || (bytes[0] == 192 && bytes[1] == 168)
    }

    func body(listenerPort: UInt16) throws -> Data {
        guard listenerPort != 0 else { throw ValidationError.invalidBody }
        let body = try bodyForListenerPort(listenerPort)
        guard !body.isEmpty, body.count <= 4_096 else { throw ValidationError.invalidBody }
        return body
    }
}

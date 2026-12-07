import Foundation
import Network
import WebKit

/// AppClipReverseConnector — the App Clip hotspot branch's inbound TCP provider.
/// It opens one non-Bonjour listener, asks WebKit to POST the opaque authenticated bootstrap body,
/// waits for both Android's HTTP 202 and one accepted connection, then hands that unstarted connection
/// to `FileSender`. Every timeout/cancel/failure tears down the listener, WebKit load, and pending socket.
/// Only a socket whose remote IP matches an authenticated bootstrap candidate may win the race; other
/// inbound sockets are cancelled and do not displace Android's callback.
/// Status: source/static checked only; the signed App Clip listener + WebKit combination is device-UNVERIFIED.
@MainActor
final class AppClipReverseConnector: SendConnectionProvider {
    enum ReverseError: Error, LocalizedError {
        case listenerFailed(String)
        case listenerUnavailable
        case timedOut
        case cancelled

        var errorDescription: String? {
            switch self {
            case .listenerFailed(let detail): return "Direct-connection listener failed: \(detail)"
            case .listenerUnavailable: return "Direct-connection listener did not expose a port"
            case .timedOut: return "Android did not connect back in time"
            case .cancelled: return "Direct connection was cancelled"
            }
        }
    }

    var onStatus: ((SendConnectionStatus) -> Void)?
    var onWebViewChanged: ((WKWebView?) -> Void)? {
        didSet {
            webKitClient.onWebViewChanged = onWebViewChanged
        }
    }

    private let request: ReverseBootstrapRequest
    private let timeout: TimeInterval
    private let expectedRemoteHosts: [NWEndpoint.Host]
    private let webKitClient = WebKitBootstrapClient()
    private var listener: NWListener?
    private var acceptedConnection: NWConnection?
    private var bootstrapAccepted = false
    private var continuation: CheckedContinuation<NWConnection, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var finished = false

    init(request: ReverseBootstrapRequest, timeout: TimeInterval = 25) {
        self.request = request
        self.timeout = timeout
        self.expectedRemoteHosts = request.candidates.compactMap { $0.host }.map { NWEndpoint.Host($0) }
    }

    func acquire() async throws -> NWConnection {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                start(continuation)
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel() }
        }
    }

    func cancel() {
        complete(.failure(ReverseError.cancelled))
    }

    private func start(_ continuation: CheckedContinuation<NWConnection, Error>) {
        guard self.continuation == nil, !finished else {
            continuation.resume(throwing: ReverseError.cancelled)
            return
        }
        self.continuation = continuation
        onStatus?(.preparing)

        do {
            let parameters = NWParameters.tcp
            #if targetEnvironment(simulator)
            // SIM-ONLY (clip-sim-transfer.yml): the Simulator has no Wi-Fi interface; the fake Android
            // (tools/fake_android_peer.py) dials back over the Mac's 192.168.49.1 loopback alias.
            DiagLog.log("SIM listener without wifi-only interface requirement")
            #else
            parameters.requiredInterfaceType = .wifi
            #endif
            parameters.prohibitedInterfaceTypes = [.cellular]
            let listener = try NWListener(using: parameters, on: .any)
            listener.newConnectionLimit = 8
            self.listener = listener

            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in
                    guard let self else { connection.cancel(); return }
                    guard case .hostPort(let remoteHost, _) = connection.endpoint,
                          self.expectedRemoteHosts.contains(remoteHost) else {
                        connection.cancel()
                        return
                    }
                    guard !self.finished, self.acceptedConnection == nil else {
                        connection.cancel()
                        return
                    }
                    self.acceptedConnection = connection
                    self.finishIfReady()
                }
            }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in self?.handle(state) }
            }
            listener.start(queue: .main)
            timeoutTask = Task { @MainActor [weak self] in
                guard let self else { return }
                try? await Task.sleep(nanoseconds: UInt64(self.timeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self.complete(.failure(ReverseError.timedOut))
            }
        } catch {
            complete(.failure(ReverseError.listenerFailed(error.localizedDescription)))
        }
    }

    private func handle(_ state: NWListener.State) {
        guard !finished else { return }
        switch state {
        case .ready:
            guard let rawPort = listener?.port?.rawValue, rawPort != 0 else {
                complete(.failure(ReverseError.listenerUnavailable))
                return
            }
            do {
                let body = try request.body(listenerPort: rawPort)
                onStatus?(.listenerReady(port: rawPort))
                onStatus?(.bootstrapSent)
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    do {
                        try await self.webKitClient.perform(request: self.request, body: body)
                        self.bootstrapAccepted = true
                        self.onStatus?(.awaitingAndroid)
                        self.finishIfReady()
                    } catch {
                        self.complete(.failure(ReverseError.listenerFailed(error.localizedDescription)))
                    }
                }
            } catch {
                complete(.failure(error))
            }
        case .failed(let error):
            complete(.failure(ReverseError.listenerFailed(error.localizedDescription)))
        case .cancelled:
            if !finished { complete(.failure(ReverseError.cancelled)) }
        default:
            break
        }
    }

    private func finishIfReady() {
        guard bootstrapAccepted, let acceptedConnection else { return }
        onStatus?(.accepted)
        complete(.success(acceptedConnection), preserveAcceptedConnection: true)
    }

    private func complete(_ result: Result<NWConnection, Error>, preserveAcceptedConnection: Bool = false) {
        guard !finished, let continuation else { return }
        finished = true
        self.continuation = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
        if !preserveAcceptedConnection { acceptedConnection?.cancel() }
        acceptedConnection = nil
        webKitClient.cancel()
        switch result {
        case .success(let connection): continuation.resume(returning: connection)
        case .failure(let error): continuation.resume(throwing: error)
        }
    }
}

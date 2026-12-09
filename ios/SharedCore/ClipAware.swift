import Foundation
import Network
#if canImport(WiFiAware)
import WiFiAware
#endif

/// ClipAware — Wi-Fi Aware, the MAIN iPhone -> Android path (the Android's DIRECT- network is the fallback).
/// Purpose (user 2026-12-09): connect to an Android that was paired once through Apple's device picker, with no
/// hotspot join. Reused: aware-bridge `AwareTransport` (service extension + WACapabilities gate); here the classic
/// `NWBrowser` + `NWConnection` route is used (`WASubscriberBrowser.makeDescriptor()/configureParameters`) so the
/// existing `FileSender` runs unchanged on the Aware connection.
/// Invocation: `ClipSendCoordinator.runSend` when the tag says the Android supports it (`aw=1`);
/// `ClipAwarePairButton` (home screen) for the one-time pairing.
/// Contract: returns nil (and logs why) when unsupported, unpaired, not found in time, or the browse fails — the
/// caller then joins the hotspot as before. The Simulator has no Wi-Fi Aware, so every simulator run takes the
/// fallback and nothing changes there.
/// Status: compile-checked in CI only; needs a real iPhone 12+ on iOS 26 with the Wi-Fi Aware capability.
enum ClipAware {
    /// Must equal the Info.plist WiFiAwareServices key and the Android's ClipAwareHost.SERVICE_NAME.
    static let serviceName = "_clipdrop._tcp"

    static var isSupported: Bool {
        #if canImport(WiFiAware)
        if #available(iOS 26.0, *) { return WACapabilities.supportedFeatures.contains(.wifiAware) }
        #endif
        return false
    }

}

/// ClipAwareConnector — finds a paired Android and returns an unstarted NWConnection to it, or nil (logged).
/// Not actor-isolated on purpose (same as FileSender): its NWBrowser handlers run on its own serial queue.
final class ClipAwareConnector {
    private let queue = DispatchQueue(label: "clipdrop.aware.browse")

    func pairedConnection(timeout: TimeInterval) async -> NWConnection? {
        #if canImport(WiFiAware)
        if #available(iOS 26.0, *) {
            guard ClipAware.isSupported else { DiagLog.log("aware: this iPhone has no Wi-Fi Aware"); return nil }
            return await browsePaired(timeout: timeout)
        }
        #endif
        DiagLog.log("aware: needs iOS 26")
        return nil
    }
}

#if canImport(WiFiAware)
@available(iOS 26.0, *)
extension WASubscribableService {
    /// Our service, as declared in Info.plist (nil if the key is missing, e.g. the standalone spike).
    static var clipdrop: WASubscribableService? { allServices[ClipAware.serviceName] }
}

@available(iOS 26.0, *)
extension ClipAware {
    /// Subscriber for our service toward `devices` (.allPairedDevices to connect, .userSpecifiedDevices to pair).
    static func subscriberProvider(_ devices: WASubscriberBrowser.Devices) -> WASubscriberBrowser? {
        guard let service = WASubscribableService.clipdrop else {
            DiagLog.log("aware: \(serviceName) missing from Info.plist WiFiAwareServices")
            return nil
        }
        return WASubscriberBrowser.wifiAware(.connecting(to: devices, from: service), active: nil)
    }
}

@available(iOS 26.0, *)
extension ClipAwareConnector {
    func browsePaired(timeout: TimeInterval) async -> NWConnection? {
        guard let provider = ClipAware.subscriberProvider(.allPairedDevices) else { return nil }
        let params = provider.configureParameters(NWParameters.tcp)
        let browser = NWBrowser(for: provider.makeDescriptor(), using: params)
        let queue = self.queue
        // One-shot box; every handler runs on `queue`, so `done` needs no lock (same pattern as FileSender).
        final class Once: @unchecked Sendable {
            var done = false
            let browser: NWBrowser
            let cont: CheckedContinuation<NWEndpoint?, Never>
            init(browser: NWBrowser, cont: CheckedContinuation<NWEndpoint?, Never>) {
                self.browser = browser
                self.cont = cont
            }
            func finish(_ endpoint: NWEndpoint?) {
                guard !done else { return }
                done = true
                browser.cancel()
                cont.resume(returning: endpoint)
            }
        }
        let endpoint: NWEndpoint? = await withCheckedContinuation { cont in
            let once = Once(browser: browser, cont: cont)
            browser.browseResultsChangedHandler = { results, _ in
                guard let first = results.first else { return }
                DiagLog.log("aware: found paired Android \(first.endpoint)")
                once.finish(first.endpoint)
            }
            browser.stateUpdateHandler = { state in
                switch state {
                case .ready: DiagLog.log("aware: looking for a paired Android")
                case .waiting(let e): DiagLog.log("aware: browse waiting \(e)")
                case .failed(let e): DiagLog.log("aware: browse failed \(e)"); once.finish(nil)
                default: break
                }
            }
            browser.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                if !once.done { DiagLog.log("aware: no paired Android found in \(Int(timeout))s") }
                once.finish(nil)
            }
        }
        guard let endpoint else { return nil }
        return NWConnection(to: endpoint, using: params)
    }
}
#endif

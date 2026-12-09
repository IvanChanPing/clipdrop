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
/// Contract: `ClipAwareConnector.gate` decides ONCE, before any connection, between Wi-Fi Aware (both phones have it
/// and are paired) and Wi-Fi Direct; the send then uses only that path (user 2026-12-09: no try-fail-retry). The
/// Simulator has no Wi-Fi Aware, so the gate always picks Wi-Fi Direct there and nothing changes in simulator runs.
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

    /// THE gate (user 2026-12-09: "one gate at the beginning"): Wi-Fi Aware only when the Android has it (tag
    /// aw=1), this iPhone has it, and the two are already paired. Checked once, before any connection attempt,
    /// and logged either way; the caller then uses exactly that one path.
    static func gate(androidAware: Bool) async -> Bool {
        let iphoneAware = ClipAware.isSupported
        var paired = false
        #if canImport(WiFiAware)
        if #available(iOS 26.0, *), androidAware, iphoneAware {
            paired = await pairedDeviceExists(within: 2)
        }
        #endif
        let use = androidAware && iphoneAware && paired
        DiagLog.log("transport gate: android aware=\(androidAware) iphone aware=\(iphoneAware) paired=\(paired)"
                    + " -> \(use ? "Wi-Fi Aware" : "Wi-Fi Direct")")
        return use
    }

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
    /// True when the app has at least one paired Wi-Fi Aware device: the first snapshot of
    /// WAPairedDevice.allDevices (a local list, no radio traffic), bounded by `seconds`.
    static func pairedDeviceExists(within seconds: Double) async -> Bool {
        await withTaskGroup(of: Bool?.self) { group in
            group.addTask {
                do {
                    for try await devices in WAPairedDevice.allDevices {
                        DiagLog.log("aware gate: paired devices \(devices.values.map { $0.name ?? "?" })")
                        return !devices.isEmpty
                    }
                } catch {
                    DiagLog.log("aware gate: paired list failed \(error)")
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first: Bool? = await group.next() ?? nil
            group.cancelAll()
            if first == nil { DiagLog.log("aware gate: no paired-device answer in \(seconds)s") }
            return first ?? false
        }
    }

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

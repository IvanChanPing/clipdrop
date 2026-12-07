import Foundation
import NetworkExtension

/// Joins the Android phone's LocalOnlyHotspot. NEHotspotConfiguration is one of the few
/// networking entitlements explicitly allowed in an App Clip. Mac-build-UNVERIFIED.
enum HotspotJoiner {
    static func join(ssid: String, pass: String) async throws {
        #if targetEnvironment(simulator)
        // SIM-ONLY stand-in (clip-sim-transfer.yml): NEHotspotConfigurationManager is not supported in the
        // Simulator, so the "joining hotspot" step is logged and kept visible, then the Mac network is used.
        DiagLog.log("SIM hotspot join stand-in ssidLength=\(ssid.count) (Simulator has no Wi-Fi)")
        try await Task.sleep(nanoseconds: 1_500_000_000)
        return
        #else
        let cfg = NEHotspotConfiguration(ssid: ssid, passphrase: pass, isWEP: false)
        cfg.joinOnce = true   // ephemeral: don't persist the Android hotspot in saved networks
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            NEHotspotConfigurationManager.shared.apply(cfg) { error in
                // "already associated" is not a real failure.
                if let e = error as NSError?,
                   e.domain == NEHotspotConfigurationErrorDomain,
                   e.code == NEHotspotConfigurationError.alreadyAssociated.rawValue {
                    cont.resume(); return
                }
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            }
        }
        #endif
    }

    static func remove(ssid: String) {
        #if targetEnvironment(simulator)
        DiagLog.log("SIM hotspot remove stand-in")
        #else
        NEHotspotConfigurationManager.shared.removeConfiguration(forSSID: ssid)
        #endif
    }
}

import Foundation
import NetworkExtension

/// Joins the Android phone's LocalOnlyHotspot. NEHotspotConfiguration is one of the few
/// networking entitlements explicitly allowed in an App Clip. Mac-build-UNVERIFIED.
enum HotspotJoiner {
    static func join(ssid: String, pass: String) async throws {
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
    }

    static func remove(ssid: String) {
        NEHotspotConfigurationManager.shared.removeConfiguration(forSSID: ssid)
    }
}

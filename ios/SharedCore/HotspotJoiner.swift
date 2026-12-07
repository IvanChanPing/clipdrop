import Foundation
import NetworkExtension

/// Joins the Android phone's LocalOnlyHotspot. NEHotspotConfiguration is one of the few
/// networking entitlements explicitly allowed in an App Clip. Mac-build-UNVERIFIED.
enum HotspotJoiner {
    static func join(ssid: String, pass: String) async throws {
        #if targetEnvironment(simulator)
        // SIM-ONLY: call the REAL NEHotspotConfigurationManager.apply and record what iOS does with it
        // (error, prompt, or nothing) — then carry on over the Mac network, since a Simulator cannot join
        // Wi-Fi. A 10 s guard stops a missing callback from hanging the send. Result -> DiagLog (box collector).
        let cfg = NEHotspotConfiguration(ssid: ssid, passphrase: pass, isWEP: false)
        cfg.joinOnce = true
        let once = SimOnce()
        let started = Date()
        let outcome: String = await withCheckedContinuation { cont in
            NEHotspotConfigurationManager.shared.apply(cfg) { error in
                guard once.take() else { return }
                if let e = error as NSError? {
                    cont.resume(returning: "error \(e.domain)#\(e.code) \(e.localizedDescription)")
                } else {
                    cont.resume(returning: "no error")
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                if once.take() { cont.resume(returning: "no callback within 10 s") }
            }
        }
        DiagLog.log("SIM real NEHotspotConfiguration.apply -> \(outcome) after \(String(format: "%.1f", Date().timeIntervalSince(started)))s; continuing over the Mac network")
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

    #if targetEnvironment(simulator)
    /// One-shot gate so either the apply callback or the timeout resumes the continuation, never both.
    private final class SimOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
    }
    #endif

    static func remove(ssid: String) {
        #if targetEnvironment(simulator)
        DiagLog.log("SIM hotspot remove stand-in")
        #else
        NEHotspotConfigurationManager.shared.removeConfiguration(forSSID: ssid)
        #endif
    }
}

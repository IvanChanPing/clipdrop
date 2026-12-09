import SwiftUI
import Network
#if canImport(DeviceDiscoveryUI) && canImport(WiFiAware)
import DeviceDiscoveryUI
import WiFiAware
#endif

/// awarePairButton — small "Pair with Android" text button with a link icon, centred under the home screen's main
/// button(s). Shown ONLY on an iPhone with Wi-Fi Aware (iOS 26, never the Simulator, so screenshots don't change).
/// Tapping it opens Apple's device picker (DeviceDiscoveryUI `DevicePicker`): pick the Android, type the code the
/// Android shows. That one-time pairing lets `ClipSendCoordinator` connect over Wi-Fi Aware first next time.
/// Added 2026-12-09 (user: Wi-Fi Aware = main path). Status: compile-checked in CI only.
struct ClipAwarePairButton: View {
    var body: some View {
        #if canImport(DeviceDiscoveryUI) && canImport(WiFiAware)
        if #available(iOS 26.0, *) {
            ClipAwarePairButton26()
        }
        #endif
    }
}

#if canImport(DeviceDiscoveryUI) && canImport(WiFiAware)
@available(iOS 26.0, *)
private struct ClipAwarePairButton26: View {
    var body: some View {
        if ClipAware.isSupported, let provider = ClipAware.subscriberProvider(.userSpecifiedDevices) {
            DevicePicker(provider.makeDescriptor(),
                         onSelect: { endpoint in DiagLog.log("aware: picked/paired \(endpoint)") },
                         label: {
                             Label("Pair with Android", systemImage: "link")
                                 .font(.system(size: 15, weight: .medium))
                         },
                         fallback: { EmptyView() },
                         parameters: { provider.configureParameters(NWParameters.tcp) })
                .padding(.bottom, 12)
        }
    }
}
#endif

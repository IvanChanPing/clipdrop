package com.bridge.share.radio.shizuku;

// Shizuku user-service interface for Bridge Share Direct's IN-APP privileged
// radio path. Ported from superdrop (bada-fork service-android IRadioShell).
//
// WHAT: the AIDL the app binds via Shizuku.bindUserService. Its impl
//   (RadioShellService) runs in a shell-UID process spawned by Shizuku, so it can
//   flip Wi-Fi/Bluetooth via `svc`/`cmd` shell commands that a normal app
//   (targetSdk 35) cannot.
// WHY: when Shizuku is present the app toggles radios ITSELF — no separate
//   radio-helper APK needed (BridgeRadioCoordinator prefers this path).
interface IRadioShell {
    // true if the radio was set (shell command exited 0).
    boolean setWifiEnabled(boolean enabled) = 1;

    // current Wi-Fi state per `settings get global wifi_on`, or -1 if unknown.
    int getWifiState() = 2;

    // true if Bluetooth was set (a shell command exited 0).
    boolean setBluetoothEnabled(boolean enabled) = 3;

    // current Bluetooth state per `settings get global bluetooth_on`, or -1 if unknown.
    int getBluetoothState() = 4;

    void destroy() = 16777114; // Shizuku reserves this transaction id for teardown
}

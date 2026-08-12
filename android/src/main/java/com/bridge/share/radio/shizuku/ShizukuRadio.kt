/*
 * Copyright 2026 Bada contributors. Apache-2.0.
 *
 * ShizukuRadio — Bridge Share Direct's IN-APP silent Wi-Fi/Bluetooth toggler via
 * Shizuku.
 *
 * WHAT: binds [RadioShellService] as a Shizuku user service (runs as the shell UID)
 * and asks it to flip Wi-Fi (`svc wifi` / `cmd -w wifi`) and Bluetooth
 * (`cmd bluetooth_manager` / `svc bluetooth`) and read their current state. Ported
 * from superdrop (bada-fork `radio-helper/ShizukuRadio`, which was Wi-Fi only) and
 * EXTENDED with Bluetooth to match the feature superdrop added to its in-app
 * `service-android` path (the IRadioShell + RadioShellService BT methods).
 *
 * WHAT IT'S CALLED / HOW IT'S INVOKED: not user-facing. Called from
 * [com.bridge.share.radio.BridgeRadioCoordinator]: on first acquire, if
 * [isAvailable], the coordinator captures state + enables both radios via
 * [trySetWifi]/[trySetBluetooth]; on last release it restores only what it turned
 * on. When Shizuku is NOT available the coordinator falls back to the helper-APK
 * client ([dev.superdrop.radiohelper.client.RadioHelperClient]) — same fork
 * superdrop uses.
 *
 * WHY: when the user has Shizuku, the app toggles radios ITSELF — no separate
 * radio-helper APK required. Works on OEMs (e.g. ColorOS) that clamp
 * WifiManager.setWifiEnabled()/BluetoothAdapter.enable() at modern targetSdk, with
 * no fragile hidden-AIDL binding.
 *
 * THREADING: [trySetWifi]/[trySetBluetooth]/[getWifiState]/[getBluetoothState] BLOCK
 * on the Shizuku user-service bind (up to [BIND_TIMEOUT_SECONDS]) — CALL THEM OFF
 * THE MAIN THREAD (the coordinator runs them on a background thread). [isAvailable]
 * and [needsPermission] only ping the binder and are safe on any thread.
 *
 * HOW TO TEST / STATUS: compile-only. The Shizuku bind + shell commands (esp.
 * Bluetooth) are device-UNVERIFIED until run on a phone with Shizuku granted;
 * [lastStatus] and RadioShellService's logs make the outcome legible on a device.
 */
package com.bridge.share.radio.shizuku

import android.content.ComponentName
import android.content.Context
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.IBinder
import android.util.Log
import com.bridge.share.BuildConfig
import rikka.shizuku.Shizuku
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

internal object ShizukuRadio {
    private const val TAG = "ShizukuRadio"
    private const val BIND_TIMEOUT_SECONDS = 8L

    @Volatile
    private var service: IRadioShell? = null

    init {
        // Make binder availability reliable regardless of startup timing, and drop a
        // cached service if Shizuku dies. Best-effort: if the Shizuku provider isn't
        // initialised these throw — swallowed.
        runCatching {
            Shizuku.addBinderReceivedListenerSticky { /* availability re-checked live */ }
            Shizuku.addBinderDeadListener { service = null }
        }
    }

    /** Human-readable result of the last set attempt (diagnostics). */
    @Volatile
    var lastStatus: String = "not attempted"
        private set

    /** True only when Shizuku is running AND has granted us permission. */
    val isAvailable: Boolean
        get() =
            runCatching {
                Shizuku.pingBinder() &&
                    !Shizuku.isPreV11() &&
                    Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
            }.getOrDefault(false)

    /** True if Shizuku is running but we don't yet hold its permission. */
    val needsPermission: Boolean
        get() =
            runCatching {
                Shizuku.pingBinder() &&
                    !Shizuku.isPreV11() &&
                    Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED
            }.getOrDefault(false)

    /** Flip Wi-Fi via the Shizuku user service. Blocking — call OFF the main thread. */
    fun trySetWifi(
        context: Context,
        on: Boolean,
    ): Boolean {
        val svc = ensureService(context) ?: return false
        return runCatching { svc.setWifiEnabled(on) }
            .onSuccess { lastStatus = if (it) "wifi set OK" else "wifi set returned false" }
            .getOrElse { onSvcThrew("setWifiEnabled", it); false }
    }

    /** Flip Bluetooth via the Shizuku user service. Blocking — call OFF the main thread. */
    fun trySetBluetooth(
        context: Context,
        on: Boolean,
    ): Boolean {
        val svc = ensureService(context) ?: return false
        return runCatching { svc.setBluetoothEnabled(on) }
            .onSuccess { lastStatus = if (it) "bt set OK" else "bt set returned false" }
            .getOrElse { onSvcThrew("setBluetoothEnabled", it); false }
    }

    /** Current Wi-Fi state (1 on / 0 off / -1 unknown). Blocking — call OFF the main thread. */
    fun getWifiState(context: Context): Int =
        ensureService(context)?.let { runCatching { it.wifiState }.getOrDefault(-1) } ?: -1

    /** Current Bluetooth state (1 on / 0 off / -1 unknown). Blocking — call OFF the main thread. */
    fun getBluetoothState(context: Context): Int =
        ensureService(context)?.let { runCatching { it.bluetoothState }.getOrDefault(-1) } ?: -1

    private fun onSvcThrew(
        call: String,
        t: Throwable,
    ) {
        lastStatus = "$call threw: ${t.message}"
        Log.w(TAG, "$call via Shizuku failed: ${t.message}")
        service = null // drop a dead binder so the next call rebinds
    }

    /** Guard (running / v11+ / permission) then return a live bound service, or null. */
    @Synchronized
    private fun ensureService(context: Context): IRadioShell? {
        if (!runCatching { Shizuku.pingBinder() }.getOrDefault(false)) {
            lastStatus = "Shizuku not running"
            return null
        }
        if (runCatching { Shizuku.isPreV11() }.getOrDefault(true)) {
            lastStatus = "Shizuku too old (pre-v11)"
            return null
        }
        if (!runCatching { Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED }.getOrDefault(false)) {
            lastStatus = "Shizuku permission NOT granted"
            return null
        }

        service?.let { if (it.asBinder().isBinderAlive) return it }

        val latch = CountDownLatch(1)
        val args =
            Shizuku.UserServiceArgs(
                ComponentName(context.packageName, RadioShellService::class.java.name),
            )
                .daemon(false)
                .processNameSuffix("radioshell")
                .debuggable(BuildConfig.DEBUG)
                .version(1)
        val connection =
            object : ServiceConnection {
                override fun onServiceConnected(
                    name: ComponentName?,
                    binder: IBinder?,
                ) {
                    service =
                        if (binder != null && binder.pingBinder()) {
                            IRadioShell.Stub.asInterface(binder)
                        } else {
                            null
                        }
                    latch.countDown()
                }

                override fun onServiceDisconnected(name: ComponentName?) {
                    service = null
                }
            }
        return runCatching {
            Shizuku.bindUserService(args, connection)
            latch.await(BIND_TIMEOUT_SECONDS, TimeUnit.SECONDS)
            service
        }.getOrElse {
            lastStatus = "user-service bind failed/timeout"
            Log.w(TAG, "bindUserService failed: ${it.message}")
            null
        }
    }
}

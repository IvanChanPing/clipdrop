package com.bridge.share.conn;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.net.NetworkInfo;
import android.net.wifi.p2p.WifiP2pConfig;
import android.net.wifi.p2p.WifiP2pGroup;
import android.net.wifi.p2p.WifiP2pInfo;
import android.net.wifi.p2p.WifiP2pManager;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Ported bite-for-bite from SHAREit Lite com.lenovo.anyshare.MHg
 * ("WiDiNetworkManagerEx"): the HOST-side Wi-Fi-Direct group owner. It calls
 * createGroup with an explicit DIRECT- networkName + passphrase (API 29+), which
 * brings up a group owner with no system dialog and a known SSID/PSK that can be
 * handed to the joiner out-of-band.
 *
 * Reproduces MHg.e() (doCreateGroup, SDK>=29 branch) exactly:
 *   networkName = SsidHelper.buildDirectNetworkName(...)   ("DIRECT-<band><c>-<body>", <=32)
 *   passphrase  = SsidHelper.directPassphrase(name, wm)    (md5Hex(name)[:8], or "12345678" INVITE)
 *   config      = setNetworkName + setPassphrase + setGroupOperatingBand(is5g?2:1)
 *                 + enablePersistentMode(false)
 *   manager.createGroup(channel, config, listener)
 * and resolves the group-owner IP via requestConnectionInfo (always 192.168.49.1).
 */
public final class WiDiNetworkManager {

    private static final String TAG = "WiDiNetworkManagerEx";

    public interface Callback {
        /** Group is up: hand these creds to the joiner (BLE/NFC). ip is the GO ip. */
        void onGroupReady(String networkName, String passphrase, String groupOwnerIp);
        void onGroupFailed(String reason);
        /** ClipDrop (2026-12-09): the group that was up is gone (AOSP GroupCreatedState.exit broadcasts
         *  DISCONNECTED: another app or the system took Wi-Fi Direct, Wi-Fi turned off, ...). */
        default void onGroupLost() {}
    }

    private final Context appCtx;
    private final WifiP2pManager manager;
    private WifiP2pManager.Channel channel;
    private final Object lock = new Object();
    private final AtomicBoolean receiverRegistered = new AtomicBoolean(false);

    private Callback callback;
    private WorkMode workMode = WorkMode.INVITE; // trigger flow == out-of-band creds == INVITE
    private boolean is5g = false;
    private String deviceBody;       // identity body in the DIRECT- name
    private String networkName;
    private String passphrase;
    private WifiP2pConfig pendingConfig;     // last createGroup config, kept for a one-shot BUSY retry
    private boolean clearedForBusy = false;  // guard: at most one removeGroup+retry per start()
    private boolean groupUp = false;         // CONNECTED seen for our group; main thread (onGroupLost)
    private final Handler main = new Handler(Looper.getMainLooper());

    private final WifiP2pManager.ActionListener createListener = new WifiP2pManager.ActionListener() {
        @Override public void onSuccess() { Log.i(TAG, "createGroup onSuccess"); }
        @Override public void onFailure(int reason) {
            Log.w(TAG, "createGroup onFailure reason=" + reasonStr(reason));
            // reason 2 == BUSY: the framework still holds a stale/lingering P2P group from a prior
            // session/process. Clear it and retry ONCE — done only on this failure path, so a clean
            // host pays no extra delay. If it still fails after the clear, surface the error.
            // ERROR too (ClipDrop 2026-12-09, Android 14 emulator): createGroup right after the previous session's
            // group was dropped returned 0/ERROR three times in a row; the framework still held the old group
            // (AOSP Wifi d4eb9d10bc: "supplicant keeps the group and then the next invocation fails").
            if ((reason == WifiP2pManager.BUSY || reason == WifiP2pManager.ERROR)
                    && !clearedForBusy && pendingConfig != null) {
                clearedForBusy = true;
                Log.w(TAG, "createGroup " + reasonStr(reason) + " -> removeGroup + retry");
                clearGroupThenRetry();
                return;
            }
            if (callback != null) callback.onGroupFailed(reasonStr(reason));
        }
    };

    private final WifiP2pManager.GroupInfoListener groupInfoListener = new WifiP2pManager.GroupInfoListener() {
        @Override public void onGroupInfoAvailable(WifiP2pGroup group) {
            if (group == null) return;
            // MHg.a(WifiP2pGroup): the real on-air SSID/PSK chosen by the framework.
            String ssid = group.getNetworkName();
            String psk = group.getPassphrase();
            Log.i(TAG, "onGroupInfoAvailable ssid=" + ssid + " psk=" + psk);
            WiDiNetworkManager.this.networkName = ssid;
            WiDiNetworkManager.this.passphrase = psk;
            manager.requestConnectionInfo(channel(), connectionInfoListener);
        }
    };

    private final WifiP2pManager.ConnectionInfoListener connectionInfoListener =
            new WifiP2pManager.ConnectionInfoListener() {
        @Override public void onConnectionInfoAvailable(WifiP2pInfo info) {
            String go = info.groupOwnerAddress == null ? null : info.groupOwnerAddress.getHostAddress();
            Log.i(TAG, "host connectionInfo groupFormed=" + info.groupFormed + " owner=" + go);
            if (info.groupFormed && info.isGroupOwner && callback != null) {
                callback.onGroupReady(networkName, passphrase, go);
            }
        }
    };

    private final BroadcastReceiver receiver = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent intent) { handleEvent(intent); }
    };

    public WiDiNetworkManager(Context ctx) {
        this.appCtx = ctx.getApplicationContext();
        this.manager = (WifiP2pManager) appCtx.getSystemService(Context.WIFI_P2P_SERVICE);
    }

    public void setWorkMode(WorkMode wm) { this.workMode = wm; }
    public void set5g(boolean v) { this.is5g = v; }

    /** Set the identity body to embed in the DIRECT- name (e.g. encoded device name). */
    public void setDeviceBody(String body) { this.deviceBody = body; }

    /** Start hosting: build the config exactly as MHg.e() and createGroup. */
    public void start(Callback cb) {
        this.callback = cb;
        registerReceiver();
        String body = deviceBody != null ? deviceBody : "bridge";
        this.networkName = SsidHelper.buildDirectNetworkName(appCtx, workMode, is5g, body);
        this.passphrase = SsidHelper.directPassphrase(networkName, workMode);
        WifiP2pConfig config = new WifiP2pConfig.Builder()
                .setNetworkName(networkName)
                .setPassphrase(passphrase)
                .setGroupOperatingBand(is5g ? WifiP2pConfig.GROUP_OWNER_BAND_5GHZ : WifiP2pConfig.GROUP_OWNER_BAND_2GHZ)
                .enablePersistentMode(false)
                .build();
        Log.i(TAG, "doCreateGroup config: " + config);
        this.pendingConfig = config;
        this.clearedForBusy = false;
        this.groupUp = false;
        createGroupWhenFree(config);
    }

    /**
     * ClipDrop tap-to-receive: host a group with a name + passphrase that were chosen while idle and are
     * already inside the NFC tag the iPhone read (ArmedCredentials), instead of deriving them here.
     * 2.4 GHz unless is5g. The config is NOT logged (it holds the passphrase).
     */
    public void startWithCredentials(Callback cb, String name, String pass, boolean is5g) {
        this.callback = cb;
        registerReceiver();
        this.networkName = name;
        this.passphrase = pass;
        WifiP2pConfig config = new WifiP2pConfig.Builder()
                .setNetworkName(name)
                .setPassphrase(pass)
                .setGroupOperatingBand(is5g ? WifiP2pConfig.GROUP_OWNER_BAND_5GHZ
                        : WifiP2pConfig.GROUP_OWNER_BAND_2GHZ)
                .enablePersistentMode(false)
                .build();
        Log.i(TAG, "doCreateGroup preset creds band=" + (is5g ? "5" : "2.4"));
        this.pendingConfig = config;
        this.clearedForBusy = false;
        this.groupUp = false;
        createGroupWhenFree(config);
    }

    /** createGroup now, or — when an earlier manager's removeGroup is still in flight — once it has answered
     *  (Briar issue 2379: "call removeGroup() and wait for the async response before calling createGroup()").
     *  Skipped if this manager was stopped meanwhile (pendingConfig no longer this config). */
    private void createGroupWhenFree(WifiP2pConfig config) {
        runWhenNoRemoval(() -> {
            if (pendingConfig != config) return;
            // Wi-Fi Direct/Aware/hotspot calls need NEARBY_WIFI_DEVICES (13+) or ACCESS_FINE_LOCATION (<=12) (SDK @RequiresPermission);
            if (!(android.os.Build.VERSION.SDK_INT >= 33
                ? appCtx.checkSelfPermission(android.Manifest.permission.NEARBY_WIFI_DEVICES)
                        == android.content.pm.PackageManager.PERMISSION_GRANTED
                : appCtx.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION)
                        == android.content.pm.PackageManager.PERMISSION_GRANTED)) {
                Log.w(TAG, "createGroup skipped: nearby-devices/location permission missing");
                if (callback != null) callback.onGroupFailed("permission missing");
                return;
            }
            manager.createGroup(channel(), config, createListener);
        });
    }

    // ---- previous-group removal gate, shared by every manager instance (each session makes a new one) ----
    private static final Object REMOVAL_LOCK = new Object();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final long REMOVAL_FALLBACK_MS = 3_000L;   // a removeGroup that never answers must not block
    private static int removalsInFlight = 0;
    private static final java.util.ArrayList<Runnable> afterRemoval = new java.util.ArrayList<>();

    private static void runWhenNoRemoval(Runnable r) {
        synchronized (REMOVAL_LOCK) {
            if (removalsInFlight > 0) {
                Log.i(TAG, "createGroup waits for the previous group's removal");
                afterRemoval.add(r);
                return;
            }
        }
        MAIN.post(r);
    }

    /** Marks one removeGroup in flight; the returned runnable ends it (idempotent; the fallback calls it too). */
    private static Runnable beginRemoval() {
        final AtomicBoolean ended = new AtomicBoolean(false);
        synchronized (REMOVAL_LOCK) { removalsInFlight++; }
        Runnable end = () -> {
            if (!ended.compareAndSet(false, true)) return;
            java.util.ArrayList<Runnable> ready = null;
            synchronized (REMOVAL_LOCK) {
                if (removalsInFlight > 0) removalsInFlight--;
                if (removalsInFlight == 0 && !afterRemoval.isEmpty()) {
                    ready = new java.util.ArrayList<>(afterRemoval);
                    afterRemoval.clear();
                }
            }
            if (ready != null) for (Runnable q : ready) MAIN.post(q);
        };
        MAIN.postDelayed(() -> {
            if (!ended.get()) Log.w(TAG, "removeGroup gave no answer in " + REMOVAL_FALLBACK_MS + " ms -> continue");
            end.run();
        }, REMOVAL_FALLBACK_MS);
        return end;
    }

    /** BUSY recovery: drop the lingering group, then retry createGroup ONCE. removeGroup's callback
     *  fires whether or not a group existed; a short settle delay lets the framework free the P2P
     *  channel before the retry. */
    private void clearGroupThenRetry() {
        WifiP2pManager.ActionListener afterRemove = new WifiP2pManager.ActionListener() {
            @Override public void onSuccess() { retryCreateGroup(); }
            @Override public void onFailure(int reason) { retryCreateGroup(); }
        };
        try {
            manager.removeGroup(channel(), afterRemove);
        } catch (Exception e) {
            retryCreateGroup();
        }
    }

    private void retryCreateGroup() {
        main.postDelayed(() -> {
            if (pendingConfig == null) return;
            if (!(android.os.Build.VERSION.SDK_INT >= 33
                ? appCtx.checkSelfPermission(android.Manifest.permission.NEARBY_WIFI_DEVICES)
                        == android.content.pm.PackageManager.PERMISSION_GRANTED
                : appCtx.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION)
                        == android.content.pm.PackageManager.PERMISSION_GRANTED)) {
                Log.w(TAG, "createGroup retry skipped: nearby-devices/location permission missing");
                if (callback != null) callback.onGroupFailed("permission missing");
                return;
            }
            Log.i(TAG, "createGroup retry after BUSY clear");
            manager.createGroup(channel(), pendingConfig, createListener);
        }, 500);
    }

    /** MHg handleEvent: on CONNECTION_STATE_CHANGE resolve group/connection info. */
    private void handleEvent(Intent intent) {
        String action = intent.getAction();
        if (WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION.equals(action)) {
            NetworkInfo ni = intent.getParcelableExtra(WifiP2pManager.EXTRA_NETWORK_INFO);
            if (ni != null && ni.isConnected()) {
                groupUp = true;
                if (!(android.os.Build.VERSION.SDK_INT >= 33
                ? appCtx.checkSelfPermission(android.Manifest.permission.NEARBY_WIFI_DEVICES)
                        == android.content.pm.PackageManager.PERMISSION_GRANTED
                : appCtx.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION)
                        == android.content.pm.PackageManager.PERMISSION_GRANTED)) {
                    Log.w(TAG, "requestGroupInfo skipped: nearby-devices/location permission missing");
                    if (callback != null) callback.onGroupFailed("permission missing");
                    return;
                }
                manager.requestGroupInfo(channel(), groupInfoListener);
            } else if (ni != null && groupUp) {
                groupUp = false;
                Log.i(TAG, "group gone");
                if (callback != null) callback.onGroupLost();
            }
        }
    }

    /**
     * ONE Wi-Fi Direct channel for the whole app, kept open between sessions (ClipDrop 2026-12-09, Android 14
     * emulator log): closing the app's last channel made WifiP2pService log "Client:com.clipdrop.app is removed"
     * and tear down the P2P interface (nl80211 deinit p2p-dev-wlan0); the next session's new channel then hit
     * createGroup 0/ERROR ("ioctl() failed [No such device]") while the interface was being rebuilt.
     * Channel.close() docs: it tells the P2P service the app's connections "can be removed". Re-created when the
     * framework drops it (onChannelDisconnected).
     */
    private static WifiP2pManager.Channel sharedChannel;

    private WifiP2pManager.Channel channel() {
        synchronized (REMOVAL_LOCK) {
            if (sharedChannel == null) {
                sharedChannel = manager.initialize(appCtx, appCtx.getMainLooper(), () -> {
                    Log.w(TAG, "channel disconnected -> re-created on next use");
                    synchronized (REMOVAL_LOCK) { sharedChannel = null; }
                });
            }
            channel = sharedChannel;
        }
        return channel;
    }

    private void registerReceiver() {
        if (receiverRegistered.compareAndSet(false, true)) {
            IntentFilter f = new IntentFilter();
            f.addAction(WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION);
            f.addAction(WifiP2pManager.WIFI_P2P_STATE_CHANGED_ACTION);
            appCtx.registerReceiver(receiver, f);
        }
    }

    private void unregisterReceiver() {
        if (receiverRegistered.compareAndSet(true, false)) {
            try { appCtx.unregisterReceiver(receiver); } catch (Exception ignored) {}
        }
    }

    /** MHg.k()/i(): remove the group and tear down. */
    public void stop() {
        groupUp = false; // our own removeGroup is not a "group lost"
        pendingConfig = null; // a queued or BUSY/ERROR-retry createGroup of this manager must not run any more
        unregisterReceiver();
        final WifiP2pManager.Channel ch = channel;
        channel = null;
        if (manager == null || ch == null) return;
        // ClipDrop 2026-12-09: the shared channel stays open (see sharedChannel); only the group is removed, and the
        // next session's createGroup waits until removeGroup has answered (runWhenNoRemoval).
        final Runnable end = beginRemoval();
        WifiP2pManager.ActionListener done = new WifiP2pManager.ActionListener() {
            @Override public void onSuccess() { Log.i(TAG, "removeGroup done"); end.run(); }
            @Override public void onFailure(int reason) {
                Log.i(TAG, "removeGroup answered " + reasonStr(reason) + " (no group?)"); end.run();
            }
        };
        try {
            manager.removeGroup(ch, done);
        } catch (Exception e) {
            end.run();
        }
    }

    /** MHg.b(int): map a WifiP2pManager failure code to text. */
    private static String reasonStr(int reason) {
        switch (reason) {
            case 0: return "0/ERROR";
            case 1: return "1/P2P_UNSUPPORTED";
            case 2: return "2/BUSY";
            default: return reason + "/UNKNOWN";
        }
    }
}

package com.bridge.share.trigger;

import android.content.ComponentName;
import android.content.Context;
import android.content.pm.PackageManager;
import android.nfc.cardemulation.HostApduService;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;

/**
 * Purpose: provide the APK's single standard NFC Forum Type-4 NDEF AID owner without coupling
 * that public AID to Bridge Share's private credentials AID.
 *
 * Invocation: {@code EngineSendController} marks the Bridge Share sender route active only while
 * its send sheet is open; {@code ClipDropService} publishes its invocation URL only after the
 * LocalOnlyHotspot and both listeners are ready. The component is disabled when neither route
 * exists, minimizing collisions with unrelated apps that also emulate a standard NDEF tag.
 *
 * Contract: Bridge Share wins only while its sender sheet is active; closing it automatically
 * exposes any still-running ClipDrop route. All APDU work is bounded and synchronous because
 * Android calls {@link #processCommandApdu(byte[], Bundle)} on the app main thread. No activity is
 * launched, no wallet role is requested, and no secret-bearing URL is logged.
 *
 * Verification boundary: host-side source/XML checks cover AID isolation, lifecycle callers, and
 * short/long NDEF encoding. Physical NFC routing and iPhone App Clip launch remain device-only.
 */
public final class SharedNdefHceService extends HostApduService {

    private static final String TAG = "SharedNdefHce";
    private static final Object LOCK = new Object();
    /** Two observations separated by this settle window are required before stale-state cleanup. */
    private static final long STALE_ROUTE_SETTLE_MS = 10_000L;

    private static final byte[] NDEF_AID = {
            (byte) 0xD2, 0x76, 0x00, 0x00, (byte) 0x85, 0x01, 0x01 };
    private static final byte[] CC_FILE_ID = { (byte) 0xE1, 0x03 };
    private static final byte[] NDEF_FILE_ID = { (byte) 0xE1, 0x04 };
    private static final byte[] OK = { (byte) 0x90, 0x00 };
    private static final byte[] FAIL = { (byte) 0x6A, (byte) 0x82 };
    private static final byte[] WRONG_LENGTH = { (byte) 0x67, 0x00 };
    private static final byte[] CC = {
            0x00, 0x0F, 0x20, 0x00, 0x3B, 0x00, 0x34, 0x04, 0x06,
            (byte) 0xE1, 0x04, 0x7F, (byte) 0xFF, 0x00, (byte) 0xFF };

    private static volatile boolean bridgeActive;
    private static volatile byte[] clipDropNdefFile;
    private static long routeGeneration;

    private byte[] selectedFile;
    private byte[] sessionNdefFile;
    /** Route snapshotted at SELECT ("clipdrop"/"bridge"/"none") and whether this read was reported. */
    private String sessionRoute = "none";
    private boolean tapReported;

    /**
     * ClipDrop tap-to-receive (piece 3): told ONCE per reader session, on the main thread, the moment a
     * reader (the iPhone) reads ClipDrop's NDEF file. That read is "the tap" that starts the Wi-Fi Direct
     * network; the URL it read was published while idle. Set by ClipDropService while armed.
     */
    public interface TapListener { void onClipDropTagRead(); }
    private static volatile TapListener tapListener;
    public static void setTapListener(TapListener listener) { tapListener = listener; }

    /** Enable/disable Bridge Share's stock-dispatch route without disturbing ClipDrop. */
    public static void setBridgeActive(Context context, boolean active) {
        synchronized (LOCK) { bridgeActive = active; routeGeneration++; }
        refreshComponentState(context, active ? "bridge active" : "bridge inactive");
    }

    /** Publish a fully prepared App Clip invocation URL and enable the standard NDEF route. */
    public static void publishClipDrop(Context context, String invocationUrl) {
        if (invocationUrl == null || !invocationUrl.startsWith("https://")) {
            throw new IllegalArgumentException("ClipDrop invocation URL must be https");
        }
        byte[] encoded = buildUriNdefFile(invocationUrl);
        synchronized (LOCK) { clipDropNdefFile = encoded; routeGeneration++; }
        refreshComponentState(context, "clipdrop ready length=" + invocationUrl.length());
    }

    /** Remove ClipDrop's route; Bridge Share remains available if its sender sheet is active. */
    public static void clearClipDrop(Context context) {
        synchronized (LOCK) { clipDropNdefFile = null; routeGeneration++; }
        refreshComponentState(context, "clipdrop cleared");
    }

    private static byte[] routeSnapshot() {
        synchronized (LOCK) {
            if (bridgeActive) return CredsHceService.snapshotNdefFile();
            return clipDropNdefFile == null ? null : clipDropNdefFile.clone();
        }
    }

    private static String routeName() {
        synchronized (LOCK) {
            if (bridgeActive) return "bridge";
            return clipDropNdefFile == null ? "none" : "clipdrop";
        }
    }

    private static void refreshComponentState(Context context, String reason) {
        Context app = context.getApplicationContext();
        boolean enabled;
        synchronized (LOCK) { enabled = bridgeActive || clipDropNdefFile != null; }
        try {
            ComponentName component = new ComponentName(app, SharedNdefHceService.class);
            int desired = enabled
                    ? PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    : PackageManager.COMPONENT_ENABLED_STATE_DISABLED;
            if (app.getPackageManager().getComponentEnabledSetting(component) != desired) {
                app.getPackageManager().setComponentEnabledSetting(
                        component, desired, PackageManager.DONT_KILL_APP);
            }
            com.bridge.share.diag.DiagLog.d(TAG,
                    "route=" + routeName() + " component=" + (enabled ? "enabled" : "disabled")
                            + " reason=" + reason);
        } catch (RuntimeException e) {
            com.bridge.share.diag.DiagLog.d(TAG,
                    "component update failed route=" + routeName() + " error="
                            + e.getClass().getSimpleName());
        }
    }

    /**
     * A missing static payload can be a process/service handover, not durable absence. Record the
     * first observation now, then disable only if the same generation is still empty after the
     * settle window. A publish/clear/owner transition increments the generation and cancels the
     * decision without relying on callback arrival order.
     */
    private static void scheduleStaleDisable(Context context) {
        Context app = context.getApplicationContext();
        final long observedGeneration;
        synchronized (LOCK) { observedGeneration = routeGeneration; }
        new Handler(Looper.getMainLooper()).postDelayed(() -> {
            synchronized (LOCK) {
                if (routeGeneration != observedGeneration
                        || bridgeActive || clipDropNdefFile != null) return;
            }
            refreshComponentState(app, "stale route confirmed after settle window");
        }, STALE_ROUTE_SETTLE_MS);
    }

    @Override
    public byte[] processCommandApdu(byte[] apdu, Bundle extras) {
        if (apdu == null || apdu.length < 4) return WRONG_LENGTH;

        if (apdu[0] == 0x00 && apdu[1] == (byte) 0xA4) {
            if (apdu[2] == 0x04) {
                if (!selectMatches(apdu, NDEF_AID)) return FAIL;
                sessionNdefFile = routeSnapshot();
                sessionRoute = routeName();
                tapReported = false;
                selectedFile = null;
                com.clipdrop.host.ClipLog.init(getApplicationContext());
                com.clipdrop.host.ClipLog.log("hce", "SELECT NDEF route=" + sessionRoute
                        + " ready=" + (sessionNdefFile != null));
                com.bridge.share.diag.DiagLog.d(TAG,
                        "SELECT standard NDEF route=" + routeName()
                                + " ready=" + (sessionNdefFile != null));
                if (sessionNdefFile == null) {
                    scheduleStaleDisable(getApplicationContext());
                    return FAIL;
                }
                return OK;
            }
            if (apdu[2] == 0x00 && apdu.length >= 7 && sessionNdefFile != null) {
                byte[] fid = { apdu[5], apdu[6] };
                if (eq(fid, CC_FILE_ID)) { selectedFile = CC_FILE_ID; return OK; }
                if (eq(fid, NDEF_FILE_ID)) { selectedFile = NDEF_FILE_ID; return OK; }
            }
            return FAIL;
        }

        if (apdu[0] == 0x00 && apdu[1] == (byte) 0xB0) {
            int offset = ((apdu[2] & 0xff) << 8) | (apdu[3] & 0xff);
            int le = apdu.length >= 5 ? (apdu[4] & 0xff) : 0;
            if (le == 0) le = 0x3B;
            byte[] src;
            if (eq(selectedFile, CC_FILE_ID)) src = CC;
            else if (eq(selectedFile, NDEF_FILE_ID)) src = sessionNdefFile;
            else return FAIL;
            if (src == null || offset > src.length) return FAIL;
            if (src == sessionNdefFile && !tapReported && "clipdrop".equals(sessionRoute)) {
                tapReported = true;
                com.clipdrop.host.ClipLog.log("hce", "NDEF READ by reader -> tap");
                TapListener l = tapListener;
                if (l != null) l.onClipDropTagRead();
            }
            int len = Math.min(le, src.length - offset);
            ByteArrayOutputStream out = new ByteArrayOutputStream(len + OK.length);
            out.write(src, offset, len);
            out.write(OK, 0, OK.length);
            return out.toByteArray();
        }
        return FAIL;
    }

    @Override
    public void onDeactivated(int reason) {
        selectedFile = null;
        sessionNdefFile = null;
        com.bridge.share.diag.DiagLog.d(TAG, "deactivated reason=" + reason);
    }

    /** Encode one absolute URI record as a Type-4 NDEF file, including long-record support. */
    static byte[] buildUriNdefFile(String uri) {
        byte[] uriBytes = uri.getBytes(StandardCharsets.UTF_8);
        int payloadLength = uriBytes.length + 1; // URI identifier code 0x00 + absolute URI
        ByteArrayOutputStream record = new ByteArrayOutputStream(payloadLength + 8);
        boolean shortRecord = payloadLength <= 0xff;
        record.write(shortRecord ? 0xD1 : 0xC1); // MB | ME | (SR when possible) | TNF_WELL_KNOWN
        record.write(1);
        if (shortRecord) {
            record.write(payloadLength);
        } else {
            record.write((payloadLength >>> 24) & 0xff);
            record.write((payloadLength >>> 16) & 0xff);
            record.write((payloadLength >>> 8) & 0xff);
            record.write(payloadLength & 0xff);
        }
        record.write('U');
        record.write(0x00);
        record.write(uriBytes, 0, uriBytes.length);

        byte[] message = record.toByteArray();
        if (message.length > 0x7fff) throw new IllegalArgumentException("NDEF message too large");
        ByteArrayOutputStream file = new ByteArrayOutputStream(message.length + 2);
        file.write((message.length >>> 8) & 0xff);
        file.write(message.length & 0xff);
        file.write(message, 0, message.length);
        return file.toByteArray();
    }

    private static boolean selectMatches(byte[] apdu, byte[] aid) {
        if (apdu.length < 5 + aid.length || (apdu[4] & 0xff) != aid.length) return false;
        for (int i = 0; i < aid.length; i++) if (apdu[5 + i] != aid[i]) return false;
        return true;
    }

    private static boolean eq(byte[] a, byte[] b) {
        if (a == null || b == null || a.length != b.length) return false;
        for (int i = 0; i < a.length; i++) if (a[i] != b[i]) return false;
        return true;
    }
}

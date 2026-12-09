package com.clipdrop.host;

import android.app.PendingIntent;
import android.content.Intent;
import android.graphics.drawable.Icon;
import android.os.Build;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

import com.bridge.share.R;
import com.bridge.share.ui.MainActivity;

/**
 * Purpose: expose the existing {@link ClipDropService} as a one-tap Quick Settings action.
 * Invocation: Android binds this class for the manifest-declared QS tile and calls
 * {@link #onClick()} after a user tap.
 * Piece 3 (2026-12-09): the tile is the "Receive from iPhone" on/off switch (receive by default). ON
 * persists the setting and arms ClipDropService (tag published, no radio until an iPhone taps; re-armed
 * after reboot); OFF stops it. Label: "Receive from iPhone" (off) / "Receiving from iPhone" (on).
 * Contract: an already-granted nearby-Wi-Fi permission toggles it without opening UI;
 * otherwise the first start opens {@link MainActivity} (its "Start ClipDrop receiver" button requests it), where Android can request it.
 * This action never reads or changes Bridge Share's separate three-state receive preference.
 * Visual: inactive says Start receiving; active says Stop receiving while the foreground receiver
 * is requested/running. Its notification distinguishes Starting, Ready, and Error states.
 * Verification boundary: source/static checks cover routing and API guards; a device build is
 * required to verify tile-picker appearance, permission UI, and the real tap path.
 */
public final class ClipDropTileService extends TileService {

    @Override
    public void onStartListening() {
        super.onStartListening();
        renderTile(ClipDropService.receiveByDefault(this));
    }

    private void renderTile(boolean active) {
        Tile tile = getQsTile();
        if (tile == null) return;
        tile.setLabel(getString(active
                ? R.string.clipdrop_tile_stop_label
                : R.string.clipdrop_tile_label));
        tile.setState(active ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        tile.setIcon(Icon.createWithResource(this, android.R.drawable.stat_sys_upload));
        tile.updateTile();
    }

    @Override
    public void onClick() {
        super.onClick();
        if (ClipDropService.receiveByDefault(this)) {
            ClipDropService.setReceiveByDefault(this, false);
            renderTile(false);
            return;
        }
        if (!hasHostPermission()) {
            openPermissionSetup();
            return;
        }
        ClipDropService.setReceiveByDefault(this, true);
        renderTile(true);
    }

    /** A tile cannot request runtime permission, so first use opens the app's setup UI. */
    private boolean hasHostPermission() {
        String permission = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                ? android.Manifest.permission.NEARBY_WIFI_DEVICES
                : android.Manifest.permission.ACCESS_FINE_LOCATION;
        return checkSelfPermission(permission)
                == android.content.pm.PackageManager.PERMISSION_GRANTED;
    }

    private void openPermissionSetup() {
        Intent intent = new Intent(this, MainActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        // TileServiceCompat (androidx.core 1.12+; bytecode read 2026-12-09): PendingIntent call on Android 14+ (the Intent
        // call throws there for apps targeting 34+), Intent call on 7-13 — the split this method did by hand, without a
        // deprecated call in our code (lint StartActivityAndCollapseDeprecated). isMutable=false -> immutable PendingIntent.
        androidx.core.service.quicksettings.TileServiceCompat.startActivityAndCollapse(this,
                new androidx.core.service.quicksettings.PendingIntentActivityWrapper(
                        this, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT, false));
    }
}

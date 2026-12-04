/*
 * Copyright (C) 2026 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

package org.lineageos.msm8956.powerprofile;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.PowerManager;
import android.os.SystemProperties;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

/**
 * Chooses the power profile. The tile only stores the choice; init applies it, and applies the
 * battery profile instead for as long as Battery Saver is on.
 */
public class ProfileTileService extends TileService {
    private final BroadcastReceiver mPowerSaveReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            update();
        }
    };

    @Override
    public void onStartListening() {
        registerReceiver(mPowerSaveReceiver,
                new IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED));
        update();
    }

    @Override
    public void onStopListening() {
        unregisterReceiver(mPowerSaveReceiver);
    }

    @Override
    public void onClick() {
        SystemProperties.set(Profiles.PROP, Profiles.next(SystemProperties.get(Profiles.PROP)));
        update();
    }

    private void update() {
        Tile tile = getQsTile();
        if (tile == null) {
            return;
        }
        String profile = Profiles.current(SystemProperties.get(Profiles.PROP));
        boolean saver = getSystemService(PowerManager.class).isPowerSaveMode();
        int name;
        if (saver) {
            name = R.string.battery_saver;
        } else if (Profiles.BATTERY.equals(profile)) {
            name = R.string.profile_battery;
        } else if (Profiles.PERFORMANCE.equals(profile)) {
            name = R.string.profile_performance;
        } else {
            name = R.string.profile_balanced;
        }
        tile.setLabel(getString(R.string.tile_label));
        tile.setSubtitle(getString(name));
        // lit while something other than the default is in force
        tile.setState(saver || !Profiles.BALANCED.equals(profile)
                ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        tile.updateTile();
    }
}

/*
 * Copyright (C) 2026 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

package org.lineageos.msm8956.powerprofile;

/** The values of the profile property; init.qcom.power.rc has an action for each. */
final class Profiles {
    static final String PROP = "persist.sys.power_profile";

    static final String BATTERY = "battery";
    static final String BALANCED = "balanced";
    static final String PERFORMANCE = "performance";

    /** In the order the tile steps through them. */
    private static final String[] ORDER = {"battery", "balanced", "performance"};

    private Profiles() {}

    /** The profile in force for a stored value: init leaves balanced for anything unknown. */
    static String current(String stored) {
        for (String profile : ORDER) {
            if (profile.equals(stored)) {
                return profile;
            }
        }
        return BALANCED;
    }

    static String next(String stored) {
        String current = current(stored);
        for (int i = 0; i < ORDER.length; i++) {
            if (ORDER[i].equals(current)) {
                return ORDER[(i + 1) % ORDER.length];
            }
        }
        return BALANCED;
    }
}

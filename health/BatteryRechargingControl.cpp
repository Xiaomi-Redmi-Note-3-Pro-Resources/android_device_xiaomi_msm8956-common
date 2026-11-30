/*
 * Copyright (C) 2018 The Android Open Source Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include "BatteryRechargingControl.h"

using aidl::android::hardware::health::BatteryStatus;
using aidl::android::hardware::health::HealthInfo;

namespace device {
namespace xiaomi {
namespace msm8956 {
namespace health {

static const std::string kChargerStatus = "sys/class/power_supply/battery/status";
static const std::string kStatusIsFull = "Full";
static const std::string kStatusIsCharging = "Charging";
static constexpr int kTransitionTime = 15 * 60;  // Seconds
static constexpr int kFullSoc = 100;

BatteryRechargingControl::BatteryRechargingControl() {
    state_ = INACTIVE;
    recharge_soc_ = 0;
}

template <typename T>
static std::optional<T> mapSysfsString(const char* str, sysfsStringEnumMap<T> map[]) {
    for (int i = 0; map[i].s; i++)
        if (!strcmp(str, map[i].s)) return map[i].val;

    return std::nullopt;
}

BatteryStatus BatteryRechargingControl::getBatteryStatus(const char* status) {
    static sysfsStringEnumMap<BatteryStatus> batteryStatusMap[] = {
            {"Unknown", BatteryStatus::UNKNOWN},
            {"Charging", BatteryStatus::CHARGING},
            {"Discharging", BatteryStatus::DISCHARGING},
            {"Not charging", BatteryStatus::NOT_CHARGING},
            {"Full", BatteryStatus::FULL},
            {NULL, BatteryStatus::UNKNOWN},
    };

    auto ret = mapSysfsString(status, batteryStatusMap);
    if (!ret) {
        LOG(ERROR) << "Unknown battery status: " << status;
        *ret = BatteryStatus::UNKNOWN;
    }

    return *ret;
}

int64_t BatteryRechargingControl::getTime(void) {
    return nanoseconds_to_seconds(systemTime(SYSTEM_TIME_BOOTTIME));
}

int BatteryRechargingControl::RemapSOC(int soc) {
    double diff_sec = getTime() - start_time_;
    double ret_soc = round(soc * (diff_sec / kTransitionTime) +
                           kFullSoc * (1 - (diff_sec / kTransitionTime)));
    LOG(INFO) << "RemapSOC: " << ret_soc;
    return ret_soc;
}

void BatteryRechargingControl::updateBatteryProperties(
        aidl::android::hardware::health::HealthInfo* health_info) {
    std::string charger_status;
    double elapsed_time;
    int cur_soc;

    if (!android::base::ReadFileToString(kChargerStatus, &charger_status)) {
        LOG(ERROR) << "Cannot read the charger status";
        return;
    }

    charger_status = android::base::Trim(charger_status);
    health_info->batteryStatus = getBatteryStatus(charger_status.c_str());

    if ((state_ == INACTIVE) && (health_info->batteryLevel < kFullSoc)) return;

    LOG(INFO) << "Entry state_: " << state_ << " charger_status: " << charger_status
              << " batteryLevel: " << health_info->batteryLevel;
    switch (state_) {
        case INACTIVE:
            state_ = WAIT_EOC;
            recharge_soc_ = 0;
        case WAIT_EOC:
            if (health_info->batteryLevel != kFullSoc) {
                state_ = INACTIVE;
                recharge_soc_ = 0;
            } else if (charger_status == kStatusIsFull) {
                state_ = RECHARGING_CYCLE;
                health_info->batteryLevel = kFullSoc;
            } else if (charger_status != kStatusIsCharging) {
                // charging stopped, assume no more power source
                start_time_ = getTime();
                state_ = NO_POWER_SOURCE;
                health_info->batteryLevel = RemapSOC(health_info->batteryLevel);
            }
            break;
        case RECHARGING_CYCLE:
            if (charger_status == kStatusIsFull) {
                recharge_soc_ = 0;
                health_info->batteryLevel = kFullSoc;
                break;
            } else if (charger_status == kStatusIsCharging) {
                // Recharging cycle start.
                if (recharge_soc_ == 0) {
                    recharge_soc_ = health_info->batteryLevel;
                    health_info->batteryLevel = kFullSoc;
                } else {
                    if (health_info->batteryLevel < recharge_soc_) {
                        // overload condition
                        start_time_ = getTime();
                        state_ = OVER_LOADING;
                        health_info->batteryLevel = RemapSOC(health_info->batteryLevel);
                    } else {
                        health_info->batteryLevel = kFullSoc;
                    }
                }
            } else {
                // charging stopped, assume no more power source
                start_time_ = getTime();
                state_ = NO_POWER_SOURCE;
                health_info->batteryLevel = RemapSOC(health_info->batteryLevel);
            }
            break;
        case OVER_LOADING:
        case NO_POWER_SOURCE:
            cur_soc = health_info->batteryLevel;
            elapsed_time = getTime() - start_time_;
            if (elapsed_time > kTransitionTime) {
                LOG(INFO) << "Time is up, leave remap";
                state_ = INACTIVE;
                break;
            } else {
                LOG(INFO) << "Diff time: " << elapsed_time;
                int battery_level = RemapSOC(health_info->batteryLevel);
                if ((battery_level == health_info->batteryLevel) && (battery_level != kFullSoc)) {
                    state_ = INACTIVE;
                    break;
                }
                health_info->batteryLevel = battery_level;
            }
            if (charger_status == kStatusIsCharging) {
                if ((health_info->batteryLevel == kFullSoc) && (cur_soc >= recharge_soc_)) {
                    // When user plug in charger and the ret_soc is still 100%
                    // Change condition to Recharging cycle to avoid the SOC
                    // show lower than 100%. (Keep 100%)
                    state_ = RECHARGING_CYCLE;
                    recharge_soc_ = health_info->batteryLevel;
                }
            }
            break;
        default:
            state_ = WAIT_EOC;
            break;
    }
    LOG(INFO) << "Exit state_: " << state_ << " batteryLevel: " << health_info->batteryLevel;
}

}  // namespace health
}  // namespace msm8956
}  // namespace xiaomi
}  // namespace device

/*
 * Copyright (C) 2019 The Android Open Source Project
 * Copyright (C) 2021-2023 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include "Lights.h"

#include <android-base/file.h>
#include <unistd.h>

using ::android::base::ReadFileToString;
using ::android::base::WriteStringToFile;

namespace aidl {
namespace android {
namespace hardware {
namespace light {

static const std::string kLCDFile = "/sys/class/leds/lcd-backlight/brightness";
static const std::string kLCDMaxFile = "/sys/class/leds/lcd-backlight/max_brightness";

#define AutoHwLight(light) \
    { .id = (int32_t)light, .type = light, .ordinal = 0 }

// List of supported lights
const static std::vector<HwLight> kAvailableLights = {AutoHwLight(LightType::BACKLIGHT)};

Lights::Lights() {
    mMaxBrightness = readIntFromFile(kLCDMaxFile, 0xFF);
}

// AIDL methods
ndk::ScopedAStatus Lights::setLightState(int32_t id, const HwLightState& state) {
    if (static_cast<LightType>(id) != LightType::BACKLIGHT)
        return ndk::ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);

    writeToFile(kLCDFile, RgbaToBrightness(state.color) * mMaxBrightness / 0xFF);

    return ndk::ScopedAStatus::ok();
}

ndk::ScopedAStatus Lights::getLights(std::vector<HwLight>* lights) {
    for (auto& light : kAvailableLights) lights->push_back(light);

    return ndk::ScopedAStatus::ok();
}

// Utils
uint32_t Lights::RgbaToBrightness(uint32_t color) {
    // Extract brightness from AARRGGBB.
    uint32_t alpha = (color >> 24) & 0xFF;

    // Retrieve each of the RGB colors
    uint32_t red = (color >> 16) & 0xFF;
    uint32_t green = (color >> 8) & 0xFF;
    uint32_t blue = color & 0xFF;

    // Scale RGB colors if a brightness has been applied by the user
     if (alpha > 0 && alpha < 255) {
        red = red * alpha / 0xFF;
        green = green * alpha / 0xFF;
        blue = blue * alpha / 0xFF;
    }

    return (77 * red + 150 * green + 29 * blue) >> 8;
}

uint32_t Lights::readIntFromFile(const std::string& path, uint32_t defaultValue) {
    std::string buf;

    if (ReadFileToString(path, &buf)) {
        return std::stoi(buf);
    }
    return defaultValue;
}

bool Lights::writeToFile(const std::string& path, uint32_t content) {
    return WriteStringToFile(std::to_string(content), path);
}

}  // namespace light
}  // namespace hardware
}  // namespace android
}  // namespace aidl

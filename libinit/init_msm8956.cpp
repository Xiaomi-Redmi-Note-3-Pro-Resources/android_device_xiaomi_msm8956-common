/*
 * Copyright (C) 2021 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#define _REALLY_INCLUDE_SYS__SYSTEM_PROPERTIES_H_
#include <sys/_system_properties.h>
#include <sys/sysinfo.h>

#include <string>

#include "vendor_init.h"

static void property_override(const std::string& prop, const std::string& value) {
    auto pi = (prop_info*) __system_property_find(prop.c_str());
    if (pi != nullptr) {
        __system_property_update(pi, value.c_str(), value.length());
    } else {
        __system_property_add(prop.c_str(), prop.length(), value.c_str(), value.length());
    }
}

void vendor_load_properties() {
    struct sysinfo sys;

    // vendor.prop carries the stock heap values, which suit the 3 GB variant.
    if (sysinfo(&sys) != 0 || (unsigned long long) sys.totalram * sys.mem_unit > 2048ull * 1024 * 1024)
        return;

    // phone-xhdpi-2048-dalvik-heap.mk
    property_override("dalvik.vm.heapstartsize", "8m");
    property_override("dalvik.vm.heapgrowthlimit", "192m");
    property_override("dalvik.vm.heapsize", "512m");
    property_override("dalvik.vm.heaptargetutilization", "0.75");
    property_override("dalvik.vm.heapminfree", "512k");
    property_override("dalvik.vm.heapmaxfree", "8m");
}

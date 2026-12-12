#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2020 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

ANDROID_ROOT="${MY_DIR}/../../.."

HELPER="${ANDROID_ROOT}/tools/extract-utils/extract_utils.sh"
if [ ! -f "${HELPER}" ]; then
    echo "Unable to find helper script at ${HELPER}"
    exit 1
fi
source "${HELPER}"

function blob_fixup() {
    case "${1}" in
        system_ext/lib64/lib-imsvideocodec.so)
            "${PATCHELF}" --add-needed "libgui_shim.so" "${2}"
            ;;
        vendor/lib/libmmcamera2_stats_modules.so)
            # kenzo camera: the data directory as below, and no system sensor or surface libraries, which
            # vendor code cannot load; the sensor bridge has the same functions and libgui's are unused
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            "${PATCHELF}" --replace-needed "libandroid.so" "libsensorndkbridge.so" "${2}"
            "${PATCHELF}" --remove-needed "libgui.so" "${2}"
            ;;
        vendor/lib/libFaceGrade.so|\
        vendor/lib/libarcsoft_beauty_shot.so)
            # kenzo camera: names a system library vendor code cannot load, and uses nothing from it
            "${PATCHELF}" --remove-needed "libandroid.so" "${2}"
            ;;
        vendor/lib/libmmqjpeg_codec.so)
            # kenzo camera: names libcrypto and uses nothing from it; unloading the two together leaves a
            # per-thread clean-up pointing into libcrypto, which crashes the camera provider
            "${PATCHELF}" --remove-needed "libcrypto.so" "${2}"
            ;;
        vendor/bin/mm-qcamera-daemon)
            # kenzo camera: the data directory as below; the daemon also destroys a lock twice,
            # which this Android's C library answers by aborting
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            "${PATCHELF}" --add-needed "libc_mutexdestroy_shim.so" "${2}"
            ;;
        vendor/lib/libmm-qcamera.so|\
        vendor/lib/libmmcamera2_cpp_module.so|\
        vendor/lib/libmmcamera2_dcrf.so|\
        vendor/lib/libmmcamera2_iface_modules.so|\
        vendor/lib/libmmcamera2_imglib_modules.so|\
        vendor/lib/libmmcamera2_mct.so|\
        vendor/lib/libmmcamera2_sensor_modules.so|\
        vendor/lib/libmmcamera_imglib.so|\
        vendor/lib/libmmcamera_pdaf.so|\
        vendor/lib/libmmcamera_pdafcamif.so|\
        vendor/lib/libmmcamera_tintless_algo.so|\
        vendor/lib/libmmcamera_tintless_bg_pca_algo.so|\
        vendor/lib/libmmcamera_tuning.so)
            # kenzo camera: vendor code may not use /data/misc/camera; same length as the new path
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            ;;
        vendor/lib64/lib_fpc_tac_shared.so)
            # the 4.9 kernel has no /sys/devices/soc.0; same length, padding kept
            sed -i 's|/sys/devices/soc\.0\x00\x00\x00\x00|/sys/devices/platform\x00|g' "${2}"
            ;;
    esac
}

# Default to sanitizing the vendor folder before extraction
CLEAN_VENDOR=true

ONLY_COMMON=
ONLY_TARGET=
KANG=
SECTION=

while [ "${#}" -gt 0 ]; do
    case "${1}" in
        --only-common )
                ONLY_COMMON=true
                ;;
        --only-target )
                ONLY_TARGET=true
                ;;
        -n | --no-cleanup )
                CLEAN_VENDOR=false
                ;;
        -k | --kang )
                KANG="--kang"
                ;;
        -s | --section )
                SECTION="${2}"; shift
                CLEAN_VENDOR=false
                ;;
        * )
                SRC="${1}"
                ;;
    esac
    shift
done

if [ -z "${SRC}" ]; then
    SRC="adb"
fi

if [ -z "${ONLY_TARGET}" ]; then
    # Initialize the helper for common device
    setup_vendor "${DEVICE_COMMON}" "${VENDOR}" "${ANDROID_ROOT}" true "${CLEAN_VENDOR}"

    extract "${MY_DIR}/proprietary-files.txt" "${SRC}" "${KANG}" --section "${SECTION}"
    if [ -s "${MY_DIR}/proprietary-files-recovery.txt" ]; then
        extract "${MY_DIR}/proprietary-files-recovery.txt" "${SRC}" "${KANG}" --section "${SECTION}"
    fi
fi

if [ -z "${ONLY_COMMON}" ] && [ -s "${MY_DIR}/../${DEVICE}/proprietary-files.txt" ]; then
    # Reinitialize the helper for device
    setup_vendor "${DEVICE}" "${VENDOR}" "${ANDROID_ROOT}" false "${CLEAN_VENDOR}"

    extract "${MY_DIR}/../${DEVICE}/proprietary-files.txt" "${SRC}" "${KANG}" --section "${SECTION}"
    if [ -s "${MY_DIR}/../${DEVICE}/proprietary-files-recovery.txt" ]; then
        extract "${MY_DIR}/../${DEVICE}/proprietary-files-recovery.txt" "${SRC}" "${KANG}" --section "${SECTION}"
    fi
fi

"${MY_DIR}/setup-makefiles.sh"

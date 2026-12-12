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
        system_ext/lib64/lib-imscamera.so|\
        system_ext/lib64/lib-imsvideocodec.so)
            "${PATCHELF}" --add-needed "libgui_shim.so" "${2}"
            ;;
        vendor/lib/libmmcamera2_stats_modules.so)
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            "${PATCHELF_0_17_2}" --replace-needed "libandroid.so" "libsensorndkbridge.so" "${2}"
            "${PATCHELF_0_17_2}" --remove-needed "libgui.so" "${2}"
            ;;
        vendor/lib/libmmcamera2_sensor_modules.so)
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            "${SIGSCAN}" -p "0F 9A AF 48 21 46 10 44 5A 46 0F 90" -P "0E 9A AF 48 21 46 50 1C 5A 46 0E 90" -f "${2}"
            "${SIGSCAN}" -p "05 9B 07 F2 CC 70 21 46 42 46 1E 44 05 96" -P "04 9B 07 F2 CC 70 21 46 42 46 5E 1C 04 96" -f "${2}"
            "${SIGSCAN}" -p "0F 9A A2 48 41 46 10 44 4A 46 0F 90" -P "0E 9A A2 48 41 46 50 1C 4A 46 0E 90" -f "${2}"
            "${SIGSCAN}" -p "D9 F8 04 20 B4 49 04 F2 CC 70 11 44 4A 46 C9 F8 04 10" -P "D9 F8 00 20 B4 49 04 F2 CC 70 51 1C 4A 46 C9 F8 00 10" -f "${2}"
            "${SIGSCAN}" -p "D9 F8 04 20 9D 49 04 F2 CC 70 11 44 4A 46 C9 F8 04 10" -P "D9 F8 00 20 9D 49 04 F2 CC 70 51 1C 4A 46 C9 F8 00 10" -f "${2}"
            "${SIGSCAN}" -p "DA F8 04 20 2B 68 A3 49 03 F2 CC 70 11 44 52 46 CA F8 04 10" -P "DA F8 00 20 2B 68 A3 49 03 F2 CC 70 51 1C 52 46 CA F8 00 10" -f "${2}"
            "${SIGSCAN}" -p "78 44 79 44 E5 F7 AA EE" -P "78 44 79 44 00 20 00 BF" -f "${2}"
            ;;
        vendor/etc/init/vendor.qti.adsprpc-service.rc)
            # kenzo's ADSP firmware has no audio protection domain: starting it makes the
            # DSP read the FastRPC remote heap through the audio-ion SMMU context and panics
            sed -i '/^service vendor.adsprpcd_audiopd /,$d' "${2}"
            ;;
        vendor/bin/xtra-daemon)
            # va_aosp.support=1 makes it download XTRA through the QTI cloud HAL (qccsyshal),
            # which we don't ship, so nothing is ever downloaded. Always use its own client:
            # "cset w8, ne" -> "mov w8, wzr" after isRunningWithVendorEnhancedFramework()
            "${SIGSCAN}" -p "1F 00 00 71 E8 07 9F 1A 19 00 00 14" -P "1F 00 00 71 E8 03 1F 2A 19 00 00 14" -f "${2}"
            ;;
        vendor/etc/init/android.hardware.gnss@2.1-service-qti.rc)
            # Stock starts it from its own init.qcom.rc; let it start with its class instead
            sed -i '/^ *disabled$/d' "${2}"
            ;;
        vendor/lib/libFaceGrade.so|\
        vendor/lib/libarcsoft_beauty_shot.so)
            "${PATCHELF}" --remove-needed "libandroid.so" "${2}"
            ;;
        vendor/lib/libmmqjpeg_codec.so)
            "${PATCHELF}" --remove-needed "libcrypto.so" "${2}"
            ;;
        vendor/bin/mm-qcamera-daemon)
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            "${PATCHELF_0_17_2}" --add-needed "libc_mutexdestroy_shim.so" "${2}"
            ;;
        vendor/lib/libmm-qcamera.so|\
        vendor/lib/libmmcamera2_cpp_module.so|\
        vendor/lib/libmmcamera2_dcrf.so|\
        vendor/lib/libmmcamera2_iface_modules.so|\
        vendor/lib/libmmcamera2_imglib_modules.so|\
        vendor/lib/libmmcamera2_mct.so|\
        vendor/lib/libmmcamera_imglib.so|\
        vendor/lib/libmmcamera_pdaf.so|\
        vendor/lib/libmmcamera_pdafcamif.so|\
        vendor/lib/libmmcamera_tintless_algo.so|\
        vendor/lib/libmmcamera_tintless_bg_pca_algo.so|\
        vendor/lib/libmmcamera_tuning.so)
            sed -i 's|/data/misc/camera|/data/vendor/qcam|g' "${2}"
            ;;
        vendor/lib64/lib_fpc_tac_shared.so)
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

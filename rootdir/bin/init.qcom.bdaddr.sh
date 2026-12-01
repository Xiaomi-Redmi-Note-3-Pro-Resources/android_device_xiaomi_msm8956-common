#!/vendor/bin/sh
#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#
# Hand the factory Bluetooth address to the Bluetooth HAL.
# Qualcomm NV item: 3 header bytes, then the address, least significant first.

nv=${1:-/mnt/vendor/persist/.bt_nv.bin}
out=${2:-/data/vendor/etc/bluetooth_bdaddr}

set -- $(od -An -tx1 -v "$nv" 2>/dev/null)
[ $# -eq 9 ] && [ "$3" = 06 ] || exit 1
[ "$4$5$6$7$8$9" != 000000000000 ] || exit 1

printf '%s:%s:%s:%s:%s:%s' "$9" "$8" "$7" "$6" "$5" "$4" > "$out" &&
    chown bluetooth:bluetooth "$out" 2>/dev/null
chmod 0640 "$out"

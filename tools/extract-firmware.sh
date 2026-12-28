#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Extract required stock proprietary firmware blobs from a Realme 8 Pro (RMX3081)
# into mainline/firmware/ so build_boot.sh can assemble a self-contained boot image.
#
# Modes:
#   1. From Android / TWRP over ADB:
#        ./tools/extract-firmware.sh --adb
#   2. From an already-extracted stock vendor/firmware directory on your host:
#        ./tools/extract-firmware.sh --vendor-dir /path/to/vendor/firmware [--modem-dir /path/to/modem/image]
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FW_OUT="${REPO_DIR}/mainline/firmware/firmware"
MODEM_OUT="${REPO_DIR}/mainline/firmware/firmware_mnt/image"

MODE=""
VENDOR_DIR=""
MODEM_DIR=""

usage() {
    cat <<'EOF'
Usage: extract-firmware.sh (--adb | --vendor-dir <path>) [--modem-dir <path>]

Extracts the device-specific Qualcomm/Awinic firmware blobs that cannot be
redistributed in git:
  - GPU ZAP & GMU:  a615_zap.{mdt,b00,b01,b02,elf}, a618_gmu.bin, a630_gmu.bin, a630_sqe.fw
  - Speaker DSP:    aw88261_acf.bin (optional, if present in stock vendor)
  - Wi-Fi board:    bdwlan.bin (optional; also symlinked from UFS modem partition at boot)

Options:
  --adb                Pull blobs directly from the phone via ADB (stock Android or TWRP)
  --vendor-dir <dir>   Copy blobs from a local extracted /vendor/firmware directory
  --modem-dir <dir>    Optional local extracted /vendor/firmware_mnt/image directory
  -h, --help           Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --adb) MODE="adb" ;;
        --vendor-dir)
            [ "$#" -ge 2 ] || { echo "ERROR: --vendor-dir requires a path" >&2; exit 2; }
            MODE="dir"
            VENDOR_DIR="$2"
            shift
            ;;
        --modem-dir)
            [ "$#" -ge 2 ] || { echo "ERROR: --modem-dir requires a path" >&2; exit 2; }
            MODEM_DIR="$2"
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        *) echo "ERROR: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

[ -n "$MODE" ] || { usage >&2; exit 2; }

mkdir -p "$FW_OUT" "$MODEM_OUT"

REQUIRED_VENDOR=(
    a615_zap.mdt
    a615_zap.b00
    a615_zap.b01
    a615_zap.b02
    a615_zap.elf
    a618_gmu.bin
)

OPTIONAL_VENDOR=(
    a630_gmu.bin
    a630_sqe.fw
    aw88261_acf.bin
)

missing=0

if [ "$MODE" = "adb" ]; then
    command -v adb >/dev/null 2>&1 || { echo "ERROR: adb not found in PATH" >&2; exit 1; }
    adb get-state >/dev/null 2>&1 || { echo "ERROR: no ADB device connected" >&2; exit 1; }

    echo "==> Pulling vendor firmware blobs via ADB"
    for f in "${REQUIRED_VENDOR[@]}"; do
        if ! adb pull "/vendor/firmware/${f}" "${FW_OUT}/${f}"; then
            echo "MISSING (required): /vendor/firmware/${f}" >&2
            missing=1
        fi
    done
    for f in "${OPTIONAL_VENDOR[@]}"; do
        adb pull "/vendor/firmware/${f}" "${FW_OUT}/${f}" 2>/dev/null || \
            adb pull "/vendor/firmware/awinic/${f}" "${FW_OUT}/${f}" 2>/dev/null || true
    done
    adb pull "/vendor/firmware_mnt/image/bdwlan.bin" "${MODEM_OUT}/bdwlan.bin" 2>/dev/null || true
else
    [ -d "$VENDOR_DIR" ] || { echo "ERROR: directory not found: $VENDOR_DIR" >&2; exit 1; }
    echo "==> Copying vendor firmware blobs from ${VENDOR_DIR}"
    for f in "${REQUIRED_VENDOR[@]}"; do
        if [ -f "${VENDOR_DIR}/${f}" ]; then
            cp -f "${VENDOR_DIR}/${f}" "${FW_OUT}/${f}"
        else
            echo "MISSING (required): ${VENDOR_DIR}/${f}" >&2
            missing=1
        fi
    done
    for f in "${OPTIONAL_VENDOR[@]}"; do
        if [ -f "${VENDOR_DIR}/${f}" ]; then
            cp -f "${VENDOR_DIR}/${f}" "${FW_OUT}/${f}"
        fi
    done
    if [ -n "$MODEM_DIR" ] && [ -f "${MODEM_DIR}/bdwlan.bin" ]; then
        cp -f "${MODEM_DIR}/bdwlan.bin" "${MODEM_OUT}/bdwlan.bin"
    fi
fi

if [ "$missing" -ne 0 ]; then
    echo "ERROR: one or more required firmware blobs could not be extracted." >&2
    exit 1
fi

echo "==> Firmware extraction complete:"
ls -lh "$FW_OUT"

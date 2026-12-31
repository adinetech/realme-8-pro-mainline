#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Run in rmx3081-mainline-builder (AArch64 Ubuntu) with the repo at /work.
# Produces a portable rootfs overlay; credentials are deliberately excluded.
set -euo pipefail
WORK=${WORK:-/work}
STAGE=/tmp/rmx3081-wifi-runtime
OUT=${1:-$WORK/out/layer9-wifi-runtime.tar.gz}
FW="$WORK/mainline/firmware/linux-firmware/mt7601u.bin"
LICENSE="$WORK/mainline/firmware/linux-firmware/LICENCE.ralink_a_mediatek_company_firmware"

[ -f "$FW" ] || curl --connect-timeout 5 --max-time 30 --fail --location \
    "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/mediatek/mt7601u.bin" -o "$FW"
[ -f "$LICENSE" ] || curl --connect-timeout 5 --max-time 30 --fail --location \
    "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/LICENSES/LICENCE.ralink_a_mediatek_company_firmware" -o "$LICENSE"
echo '4511b1d840e22aea2bf5fdca419c91c0d94cbfb291b9ac4f8be6d9100d1a7046  '"$FW" | sha256sum -c -
[ "$(uname -m)" = aarch64 ] || { echo 'An AArch64 builder is required' >&2; exit 1; }

rm -rf "$STAGE"
RUNTIME="$STAGE/usr/local/wifitools"
mkdir -p "$RUNTIME/lib/aarch64-linux-gnu" "$STAGE/usr/local/bin" \
    "$STAGE/usr/local/etc" "$STAGE/usr/local/firmware" \
    "$STAGE/usr/local/share/doc/mt7601u-firmware" "$STAGE/lib/firmware"
cp /usr/sbin/wpa_supplicant /usr/sbin/iw "$RUNTIME/"
cp /bin/busybox "$RUNTIME/busybox"
cp /lib/aarch64-linux-gnu/ld-linux-aarch64.so.1 "$RUNTIME/ld-linux-aarch64.so.1"
for binary in /usr/sbin/wpa_supplicant /usr/sbin/iw; do
    ldd "$binary" | awk '{ if ($3 ~ /^\//) print $3; else if ($1 ~ /^\//) print $1 }' |
        while read -r library; do
            case "$library" in */ld-linux-aarch64.so.1) continue ;; esac
            cp -L "$library" "$RUNTIME/lib/aarch64-linux-gnu/"
        done
done
# The persistent camera runtime already carries the same glibc loader and
# libc/libm/libcap. Link to those instead of duplicating ~2.3 MiB.
rm -f "$RUNTIME/ld-linux-aarch64.so.1"
ln -s ../camtools/ld-linux-aarch64.so.1 "$RUNTIME/ld-linux-aarch64.so.1"
for shared in libc.so.6 libm.so.6 libcap.so.2; do
    rm -f "$RUNTIME/lib/aarch64-linux-gnu/$shared"
    ln -s ../../../camtools/lib/aarch64-linux-gnu/"$shared" \
        "$RUNTIME/lib/aarch64-linux-gnu/$shared"
done
install -m 0755 "$WORK/tools/legacy/rmx3081-wpa_supplicant" "$STAGE/usr/local/bin/wpa_supplicant"
install -m 0755 "$WORK/tools/legacy/rmx3081-iw" "$STAGE/usr/local/bin/iw"
cat > "$STAGE/usr/local/bin/udhcpc" <<'EOF'
#!/bin/sh
exec /usr/local/wifitools/busybox udhcpc "$@"
EOF
chmod 0755 "$STAGE/usr/local/bin/udhcpc"
install -m 0755 "$WORK/tools/legacy/rmx3081-wifi-up" "$STAGE/usr/local/bin/rmx3081-wifi-up"
install -m 0755 "$WORK/tools/rmx3081-pan-up" "$STAGE/usr/local/bin/rmx3081-pan-up"
install -m 0755 "$WORK/tools/legacy/rmx3081-wifi-watch" "$STAGE/usr/local/bin/rmx3081-wifi-watch"
install -m 0755 "$WORK/tools/legacy/rmx3081-cam-boot-hook" "$STAGE/usr/local/bin/rmx3081-cam-boot-hook"
install -m 0755 "$WORK/tools/legacy/udhcpc-default.script" "$STAGE/usr/local/etc/udhcpc.script"
install -m 0644 "$FW" "$STAGE/usr/local/firmware/mt7601u.bin"
install -m 0644 "$LICENSE" "$STAGE/usr/local/share/doc/mt7601u-firmware/LICENCE.ralink_a_mediatek_company_firmware"
ln -s /usr/local/firmware/mt7601u.bin "$STAGE/lib/firmware/mt7601u.bin"
printf 'wpa_supplicant: '; /lib/aarch64-linux-gnu/ld-linux-aarch64.so.1 --library-path "$RUNTIME/lib/aarch64-linux-gnu" "$RUNTIME/wpa_supplicant" -v
/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1 --library-path "$RUNTIME/lib/aarch64-linux-gnu" "$RUNTIME/iw" --version
mkdir -p "$(dirname "$OUT")"
tar --numeric-owner --owner=0 --group=0 -czf "$OUT" -C "$STAGE" usr/local lib/firmware
sha256sum "$OUT"
ls -lh "$OUT"

#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Install the tested Layer 9 overlay on a mounted RMX3081 persistent rootfs.
# Usage: install-wifi-rootfs.sh <runtime.tar.gz> <mounted-rootfs>
set -eu
[ "$#" -eq 2 ] || { echo 'usage: install-wifi-rootfs.sh <runtime.tar.gz> <mounted-rootfs>' >&2; exit 2; }
ARCHIVE=$1
ROOT=$2
[ -f "$ARCHIVE" ] || { echo "missing runtime archive: $ARCHIVE" >&2; exit 1; }
[ -d "$ROOT/usr/local" ] || { echo "$ROOT is not a persistent RMX3081 rootfs" >&2; exit 1; }
# Absolute /usr/local and /lib symlinks must not be followed into the host.
[ -d "$ROOT/lib" ] && [ ! -L "$ROOT/lib" ] || { echo "$ROOT/lib must be a real directory" >&2; exit 1; }
rm -rf /tmp/rmx3081-layer9-install
mkdir -p /tmp/rmx3081-layer9-install
tar -xzf "$ARCHIVE" -C /tmp/rmx3081-layer9-install
[ -f /tmp/rmx3081-layer9-install/usr/local/firmware/mt7601u.bin ]
echo '4511b1d840e22aea2bf5fdca419c91c0d94cbfb291b9ac4f8be6d9100d1a7046  /tmp/rmx3081-layer9-install/usr/local/firmware/mt7601u.bin' | sha256sum -c -
NEED=$(du -sk /tmp/rmx3081-layer9-install/usr/local | awk '{print $1}')
FREE=$(df -Pk "$ROOT/usr/local" | awk 'NR == 2 {print $4}')
case "$NEED" in ''|*[!0-9]*) echo 'Could not check rootfs free space' >&2; exit 1 ;; esac
case "$FREE" in ''|*[!0-9]*) echo 'Could not check rootfs free space' >&2; exit 1 ;; esac
[ "$FREE" -ge "$NEED" ] || {
    echo "Insufficient rootfs space: ${NEED} KiB required, ${FREE} KiB free" >&2
    exit 1
}
mkdir -p "$ROOT/usr/local" "$ROOT/lib/firmware"
rm -rf "$ROOT/usr/local/.wifitools.layer9-new"
cp -a /tmp/rmx3081-layer9-install/usr/local/wifitools "$ROOT/usr/local/.wifitools.layer9-new"
for item in /tmp/rmx3081-layer9-install/usr/local/*; do
    [ "${item##*/}" = wifitools ] || cp -a "$item" "$ROOT/usr/local/"
done
find "$ROOT/usr/local/.wifitools.layer9-new" -type f -size 0 | grep . && {
    echo 'An empty runtime file was copied; refusing installation' >&2
    exit 1
}
rm -rf "$ROOT/usr/local/wifitools"
mv "$ROOT/usr/local/.wifitools.layer9-new" "$ROOT/usr/local/wifitools"
chmod 0755 "$ROOT/usr/local/bin/wpa_supplicant" "$ROOT/usr/local/bin/iw" \
    "$ROOT/usr/local/bin/udhcpc" "$ROOT/usr/local/bin/rmx3081-wifi-up" \
    "$ROOT/usr/local/bin/rmx3081-pan-up" \
    "$ROOT/usr/local/bin/rmx3081-wifi-watch" \
    "$ROOT/usr/local/bin/rmx3081-cam-boot-hook" "$ROOT/usr/local/etc/udhcpc.script"
rm -f "$ROOT/lib/firmware/mt7601u.bin"
ln -s /usr/local/firmware/mt7601u.bin "$ROOT/lib/firmware/mt7601u.bin"
mkdir -p "$ROOT/usr/local/etc"
chmod 0700 "$ROOT/usr/local/etc"
if [ -f "$ROOT/usr/local/etc/wpa_supplicant.conf" ]; then
    chown 0:0 "$ROOT/usr/local/etc/wpa_supplicant.conf"
    chmod 0600 "$ROOT/usr/local/etc/wpa_supplicant.conf"
fi
if [ -f "$ROOT/usr/local/bin/start-wayland.sh" ]; then
    grep -q 'rmx3081-cam-boot-hook' "$ROOT/usr/local/bin/start-wayland.sh" || \
        sed -i '/^udevd --daemon/a\
/usr/local/bin/rmx3081-cam-boot-hook || true' "$ROOT/usr/local/bin/start-wayland.sh"
    grep -q 'rmx3081-cam-boot-hook' "$ROOT/usr/local/bin/start-wayland.sh" || {
        echo 'Could not install the start-wayland.sh boot hook' >&2
        exit 1
    }
fi
rm -rf /tmp/rmx3081-layer9-install
sync
[ -L "$ROOT/lib/firmware/mt7601u.bin" ]
[ -x "$ROOT/usr/local/bin/rmx3081-wifi-up" ]
[ -x "$ROOT/usr/local/bin/rmx3081-pan-up" ]
[ -x "$ROOT/usr/local/bin/rmx3081-wifi-watch" ]
[ -x "$ROOT/usr/local/bin/wpa_supplicant" ]
[ -x "$ROOT/usr/local/bin/iw" ]
[ -x "$ROOT/usr/local/bin/udhcpc" ]
echo "Layer 9 Wi-Fi runtime installed in $ROOT"

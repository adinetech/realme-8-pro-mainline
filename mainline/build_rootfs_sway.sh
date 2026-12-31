#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Builds Alpine aarch64 rootfs (Sway + foot + wvkbd + Freedreno mesa) as ext4 image.
# Run inside: docker run --rm --platform linux/arm64 -v <repo>:/work alpine:latest sh /work/mainline/build_rootfs_sway.sh
set -e
apk add --no-cache e2fsprogs
MNT=/tmp/rootfs
rm -rf "$MNT"
mkdir -p "$MNT/etc/apk" "$MNT/dev" "$MNT/proc" "$MNT/sys" "$MNT/run" "$MNT/tmp"
cp /etc/apk/repositories "$MNT/etc/apk/repositories"
cp -R /etc/apk/keys "$MNT/etc/apk/keys"

apk --root "$MNT" --initdb --no-cache add \
  alpine-base bash coreutils iproute2 eudev seatd \
  sway foot wvkbd mesa-dri-gallium mesa-egl mesa-gles mesa-gbm \
  libinput font-dejavu evtest htop bluez bluez-tools

# Prune what we do not need to fit in ~400MB
rm -rf "$MNT"/usr/share/man "$MNT"/usr/share/doc "$MNT"/usr/share/info \
       "$MNT"/usr/share/locale "$MNT"/var/cache/apk/* \
       "$MNT"/usr/lib/libgst* "$MNT"/usr/lib/gstreamer* 2>/dev/null || true
# Keep only the DRI drivers we need (msm/kgsl via libgallium is a single .so)
ls -la "$MNT"/usr/lib/dri 2>/dev/null || true

mkdir -p "$MNT/etc/sway" "$MNT/usr/local/bin" "$MNT/var/log" "$MNT/run/user/0"

cat > "$MNT/etc/sway/config" << 'EOF'
output DSI-1 scale 3
output * bg #0b1020 solid_color
default_border none
default_floating_border none
font pango:DejaVu Sans 9
focus_follows_mouse no
seat * hide_cursor 3000
exec foot
exec wvkbd-mobintl -L 330 --fn "DejaVu Sans 10"
EOF

cat > "$MNT/usr/local/bin/start-wayland.sh" << 'EOF'
#!/bin/sh
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export XDG_RUNTIME_DIR=/run/user/0
export LIBSEAT_BACKEND=seatd
export SEATD_VTBOUND=0
export WLR_NO_HARDWARE_CURSORS=1
export XDG_SESSION_TYPE=wayland
mkdir -p /run/user/0 /run/udev /var/log
chmod 700 /run/user/0

udevd --daemon 2>/var/log/udevd.log || true
udevadm trigger --action=add 2>/dev/null || true
udevadm settle --timeout=5 2>/dev/null || true

rm -f /run/seatd.sock
seatd -g root -u root >/var/log/seatd.log 2>&1 &
sleep 1

# Try Freedreno GLES first; if sway dies within 8s fall back to pixman.
WLR_RENDERER=gles2 sway -c /etc/sway/config >/var/log/sway-gles.log 2>&1 &
SP=$!
sleep 8
if ! kill -0 $SP 2>/dev/null; then
  echo "gles2 failed, falling back to pixman" >/var/log/sway-fallback.log
  WLR_RENDERER=pixman sway -c /etc/sway/config >/var/log/sway-pixman.log 2>&1 &
fi
EOF
chmod +x "$MNT/usr/local/bin/start-wayland.sh"

USED=$(du -sm "$MNT" | cut -f1)
SIZE=$((USED + 25))
[ "$SIZE" -gt 398 ] && SIZE=398
echo "rootfs used=${USED}MB image=${SIZE}MB"
[ "$USED" -gt 372 ] && { echo "TOO BIG"; exit 1; }

IMG=/work/out/pmos-rmx3081-sway.img
rm -f "$IMG"
truncate -s ${SIZE}M "$IMG"
mkfs.ext4 -m 0 -F -d "$MNT" -L rmx3081-root "$IMG"
ls -lh "$IMG"

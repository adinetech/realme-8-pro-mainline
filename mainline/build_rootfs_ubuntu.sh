#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Reproducible Ubuntu 24.04 LTS (arm64) rootfs builder for Realme 8 Pro (RMX3081).
#
# Run on macOS/Linux via Docker/OrbStack:
#   docker run --rm --privileged --platform linux/arm64 \
#     -v "$PWD:/work" ubuntu:24.04 bash /work/mainline/build_rootfs_ubuntu.sh
#
# Output:
#   out/rmx3081-ubuntu-24.04-rootfs.tar.gz
#
# Default SSH credentials (change immediately on first login!):
#   root / rmx3081   (PermitRootLogin yes enabled for USB RNDIS 172.16.42.1 bring-up)
set -euo pipefail

WORK_DIR="${WORK_DIR:-/work}"
UBUNTU_SUITE="${UBUNTU_SUITE:-noble}"
ROOTFS_DIR="/tmp/rmx3081-ubuntu-rootfs"
OUT_TAR="${OUT_TAR:-${WORK_DIR}/out/rmx3081-ubuntu-24.04-rootfs.tar.gz}"
ROOT_PASSWORD="${ROOT_PASSWORD:-rmx3081}"
HOSTNAME_VAL="${HOSTNAME_VAL:-rmx3081-ubuntu}"

export DEBIAN_FRONTEND=noninteractive

echo "==> Installing debootstrap on host container"
apt-get update -qq
apt-get install -y --no-install-recommends ca-certificates debootstrap tar gzip >/dev/null

rm -rf "$ROOTFS_DIR"
mkdir -p "$ROOTFS_DIR" "${WORK_DIR}/out"

echo "==> Bootstrapping Ubuntu ${UBUNTU_SUITE} (arm64)"
debootstrap --arch=arm64 --variant=minbase "$UBUNTU_SUITE" "$ROOTFS_DIR" \
    http://ports.ubuntu.com/ubuntu-ports/

cat > "${ROOTFS_DIR}/etc/apt/sources.list" <<EOF
deb http://ports.ubuntu.com/ubuntu-ports/ ${UBUNTU_SUITE} main restricted universe multiverse
deb http://ports.ubuntu.com/ubuntu-ports/ ${UBUNTU_SUITE}-updates main restricted universe multiverse
deb http://ports.ubuntu.com/ubuntu-ports/ ${UBUNTU_SUITE}-security main restricted universe multiverse
EOF

mount --bind /dev "${ROOTFS_DIR}/dev"
mount --bind /proc "${ROOTFS_DIR}/proc"
mount --bind /sys "${ROOTFS_DIR}/sys"
cleanup() {
    umount -lf "${ROOTFS_DIR}/sys" 2>/dev/null || true
    umount -lf "${ROOTFS_DIR}/proc" 2>/dev/null || true
    umount -lf "${ROOTFS_DIR}/dev" 2>/dev/null || true
}
trap cleanup EXIT

echo "==> Installing core packages inside Ubuntu rootfs"
chroot "$ROOTFS_DIR" /usr/bin/env DEBIAN_FRONTEND=noninteractive bash -euo pipefail -c '
apt-get update
apt-get install -y --no-install-recommends \
    systemd systemd-sysv dbus udev kmod initramfs-tools \
    openssh-server network-manager wpasupplicant iproute2 iputils-ping \
    iptables nftables ca-certificates curl sudo nano less htop \
    bluez alsa-utils pipewire wireplumber i2c-tools v4l-utils \
    python3 python3-pil fonts-dejavu-core \
    qrtr-tools rmtfs tqftpserv protection-domain-mapper libqmi-utils
apt-get clean
rm -rf /var/lib/apt/lists/*
'

echo "==> Configuring hostname, root password, and SSH"
echo "$HOSTNAME_VAL" > "${ROOTFS_DIR}/etc/hostname"
cat > "${ROOTFS_DIR}/etc/hosts" <<EOF
127.0.0.1 localhost
127.0.1.1 ${HOSTNAME_VAL}
::1       localhost ip6-localhost ip6-loopback
EOF
echo "root:${ROOT_PASSWORD}" | chroot "$ROOTFS_DIR" chpasswd

mkdir -p "${ROOTFS_DIR}/etc/ssh/sshd_config.d"
cat > "${ROOTFS_DIR}/etc/ssh/sshd_config.d/10-rmx3081.conf" <<'EOF'
# Allow root login for initial USB RNDIS (172.16.42.1) setup; replace with SSH keys.
PermitRootLogin yes
EOF

# Install built kernel modules if present in out/
for modtar in "${WORK_DIR}"/out/modules-*.tar.gz; do
    [ -f "$modtar" ] || continue
    echo "==> Extracting kernel modules from $(basename "$modtar")"
    tar -xzf "$modtar" -C "$ROOTFS_DIR"
done

# Install all RMX3081 tools, configs, udev rules, and systemd services
echo "==> Running tools/install.sh into rootfs"
bash "${WORK_DIR}/tools/install.sh" --root "$ROOTFS_DIR" --with-oled --with-docker

cleanup
trap - EXIT

echo "==> Archiving rootfs -> ${OUT_TAR}"
tar -C "$ROOTFS_DIR" --numeric-owner -czf "$OUT_TAR" .
sha256sum "$OUT_TAR"
ls -lh "$OUT_TAR"

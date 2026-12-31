#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# One-command reproducible builder for Realme 8 Pro (RMX3081 / SM7125):
#   1. Clones sm7125-mainline/linux (pinned sm7125-7.4.0-next-20261113 @ b609c8409) if missing
#   2. Installs board DTS + ABL stubs and applies mainline/patches/0002..0019
#   3. Builds arm64 Image.gz, 15-slot DTB, and loadable kernel modules tarball
#   4. Builds the Layer 14 Ubuntu switch_root initramfs (partlabel-safe mounts)
#   5. Packs Android Boot Image v2 (build/mkbootimg.py) and AVB-signs it
#
# Run inside the aarch64 builder container:
#   docker build --platform linux/arm64 -t rmx3081-mainline-builder mainline/
#   docker run --rm --platform linux/arm64 \
#     -v "$PWD:/work" -v rmx3081_mainline_src:/src -w /work \
#     rmx3081-mainline-builder bash /work/mainline/build_boot.sh
set -euo pipefail

WORK_DIR="${WORK_DIR:-/work}"
LINUX_DIR="${LINUX_DIR:-/src/linux}"
OUT_DIR="${OUT_DIR:-/src/out_mainline}"
KERNEL_REPO="${KERNEL_REPO:-https://github.com/sm7125-mainline/linux.git}"
KERNEL_BRANCH="${KERNEL_BRANCH:-sm7125-7.4.0-next-20261113}"
KERNEL_COMMIT="${KERNEL_COMMIT:-b609c8409}"
BOOT_IMG_OUT="${BOOT_IMG_OUT:-${WORK_DIR}/out/rmx3081-mainline-boot.img}"
BOOT_PART_SIZE="${BOOT_PART_SIZE:-67108864}"

mkdir -p "$OUT_DIR" "${WORK_DIR}/out" "${WORK_DIR}/mainline/images/modules"

# 1. Fetch pinned sm7125-mainline/linux source tree if not yet cloned
if [ ! -d "${LINUX_DIR}/.git" ]; then
    echo "==> Cloning ${KERNEL_REPO} @ ${KERNEL_COMMIT}"
    mkdir -p "$(dirname "$LINUX_DIR")"
    git clone --depth=1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$LINUX_DIR" || {
        git clone "$KERNEL_REPO" "$LINUX_DIR"
        git -C "$LINUX_DIR" checkout "$KERNEL_COMMIT"
    }
fi

# 2. Install canonical RMX3081 DTS + ABL compatibility stubs
cp "${WORK_DIR}/mainline/dts/sm7125-realme-rmx3081.dts" \
    "${LINUX_DIR}/arch/arm64/boot/dts/qcom/sm7125-realme-rmx3081.dts"
cp "${WORK_DIR}/mainline/dts/abl_compat_stubs.dtsi" \
    "${LINUX_DIR}/arch/arm64/boot/dts/qcom/abl_compat_stubs.dtsi"
if ! grep -q "sm7125-realme-rmx3081.dtb" "${LINUX_DIR}/arch/arm64/boot/dts/qcom/Makefile"; then
    echo 'dtb-$(CONFIG_ARCH_QCOM) += sm7125-realme-rmx3081.dtb' \
        >> "${LINUX_DIR}/arch/arm64/boot/dts/qcom/Makefile"
fi

# 3. Apply kernel patch series idempotently
echo "==> Applying kernel patches (mainline/patches/*.patch)"
for p in "${WORK_DIR}"/mainline/patches/*.patch; do
    [ -f "$p" ] || continue
    if patch -d "$LINUX_DIR" -p1 -R --dry-run < "$p" >/dev/null 2>&1; then
        echo "    already applied: $(basename "$p")"
    else
        echo "    applying: $(basename "$p")"
        patch -d "$LINUX_DIR" -p1 < "$p"
    fi
done

# 4. Configure kernel (defconfig + sm7125.config + mainline/configs/rmx3081.fragment)
echo "==> Configuring kernel"
cd "$LINUX_DIR"
if [ ! -f "${OUT_DIR}/.config" ]; then
    make O="$OUT_DIR" ARCH=arm64 defconfig
    ./scripts/kconfig/merge_config.sh -m -O "$OUT_DIR" \
        "${OUT_DIR}/.config" "${LINUX_DIR}/arch/arm64/configs/sm7125.config"
fi
./scripts/kconfig/merge_config.sh -m -O "$OUT_DIR" \
    "${OUT_DIR}/.config" "${WORK_DIR}/mainline/configs/rmx3081.fragment"
make O="$OUT_DIR" ARCH=arm64 olddefconfig

# 5. Compile 15-slot DTB, Image.gz, and modules
NPROC="$(nproc)"
echo "==> Building DTB, Image.gz, and modules (-j${NPROC})"
make -j"$NPROC" O="$OUT_DIR" ARCH=arm64 DTC_FLAGS="-@" qcom/sm7125-realme-rmx3081.dtb
make -j"$NPROC" O="$OUT_DIR" ARCH=arm64 Image.gz modules

KREL="$(make -s O="$OUT_DIR" ARCH=arm64 kernelrelease)"
echo "==> Built kernel release: ${KREL}"

cp "${OUT_DIR}/arch/arm64/boot/Image.gz" "${WORK_DIR}/mainline/images/Image.gz"
python3 - "$OUT_DIR" "$WORK_DIR" <<'PY'
import sys
from pathlib import Path
out_dir, work_dir = Path(sys.argv[1]), Path(sys.argv[2])
dtb = (out_dir / "arch/arm64/boot/dts/qcom/sm7125-realme-rmx3081.dtb").read_bytes()
(work_dir / "mainline/images/sm7125-realme-rmx3081-15slots.dtb").write_bytes(dtb * 15)
PY

# Package loadable kernel modules tarball for the Ubuntu rootfs
MOD_STAGE="/tmp/rmx3081-modules"
rm -rf "$MOD_STAGE"
make O="$OUT_DIR" ARCH=arm64 INSTALL_MOD_PATH="$MOD_STAGE" INSTALL_MOD_STRIP=1 modules_install >/dev/null
rm -f "${MOD_STAGE}/lib/modules/${KREL}/build" "${MOD_STAGE}/lib/modules/${KREL}/source"
MOD_TAR="${WORK_DIR}/out/modules-${KREL}.tar.gz"
tar -C "$MOD_STAGE" -czf "$MOD_TAR" lib/modules
echo "==> Packaged modules: ${MOD_TAR}"

# 6. Build Layer 14 Ubuntu switch_root initramfs
echo "==> Building Layer 14 Ubuntu switch_root initramfs"
INITRAMFS_DIR="/tmp/initramfs"
rm -rf "$INITRAMFS_DIR"
mkdir -p "$INITRAMFS_DIR"/{bin,sbin,etc/dropbear,proc,sys,dev,tmp,run,mnt/pstore,mnt/modem,mnt/bt,newroot,sysroot,root/.ssh,usr/bin,usr/sbin,var/log,var/run,lib/modules,lib/firmware/qcom/sm7125/realme/rmx3081,lib/firmware/qcom,lib/firmware/qca,lib/firmware/ath10k/WCN3990/hw1.0}

for ko in \
    "${OUT_DIR}/drivers/soc/qcom/rmtfs_mem.ko" \
    "${OUT_DIR}/sound/soc/codecs/snd-soc-aw88395-lib.ko" \
    "${OUT_DIR}/sound/soc/codecs/snd-soc-aw88261.ko"; do
    [ -f "$ko" ] && cp "$ko" "${INITRAMFS_DIR}/lib/modules/"
done

cp /bin/busybox "${INITRAMFS_DIR}/bin/busybox"
for cmd in sh ash ls cat cp mv rm mkdir mount umount ip ifconfig route sleep dmesg ps kill grep sed awk chmod chown ln mknod switch_root udhcpc udhcpd telnetd insmod lsmod rmmod timeout losetup chroot df; do
    ln -sf busybox "${INITRAMFS_DIR}/bin/${cmd}"
done

copy_bin_libs() {
    local bin="$1"
    local dst="$2"
    mkdir -p "${INITRAMFS_DIR}$(dirname "$dst")"
    cp "$bin" "${INITRAMFS_DIR}${dst}"
    ldd "$bin" | awk '{if ($3 ~ /^\//) print $3; else if ($1 ~ /^\//) print $1}' | sort -u | while read -r lib; do
        mkdir -p "${INITRAMFS_DIR}$(dirname "$lib")"
        cp -L "$lib" "${INITRAMFS_DIR}${lib}"
    done
}

for b in /usr/sbin/dropbear /usr/bin/dropbearkey /sbin/wpa_supplicant /sbin/iw /usr/sbin/rfkill \
         /usr/bin/qrtr-ns /usr/bin/qrtr-lookup /usr/bin/rmtfs /usr/sbin/rmtfs \
         /usr/bin/tqftpserv /usr/sbin/tqftpserv /usr/bin/pd-mapper /usr/sbin/pd-mapper; do
    [ -x "$b" ] && copy_bin_libs "$b" "$b"
done

# Redistributable linux-firmware blobs from container image
[ -d /opt/fw ] && cp -R /opt/fw/* "${INITRAMFS_DIR}/lib/firmware/"

# Device-extracted blobs (optional if user ran tools/extract-firmware.sh)
if [ -f "${WORK_DIR}/mainline/firmware/firmware_mnt/image/bdwlan.bin" ]; then
    cp "${WORK_DIR}/mainline/firmware/firmware_mnt/image/bdwlan.bin" \
        "${INITRAMFS_DIR}/lib/firmware/ath10k/WCN3990/hw1.0/board.bin"
fi
for gfw in a618_gmu.bin a630_gmu.bin a630_sqe.fw; do
    [ -f "${WORK_DIR}/mainline/firmware/firmware/${gfw}" ] && \
        cp "${WORK_DIR}/mainline/firmware/firmware/${gfw}" "${INITRAMFS_DIR}/lib/firmware/qcom/${gfw}"
done
for zfw in a615_zap.mdt a615_zap.b00 a615_zap.b01 a615_zap.b02; do
    [ -f "${WORK_DIR}/mainline/firmware/firmware/${zfw}" ] && \
        cp "${WORK_DIR}/mainline/firmware/firmware/${zfw}" "${INITRAMFS_DIR}/lib/firmware/qcom/sm7125/realme/rmx3081/${zfw}"
done
if [ -f "${WORK_DIR}/mainline/firmware/firmware/a615_zap.elf" ]; then
    cp "${WORK_DIR}/mainline/firmware/firmware/a615_zap.elf" \
        "${INITRAMFS_DIR}/lib/firmware/qcom/sm7125/realme/rmx3081/a615_zap.mbn"
fi
if [ -f "${WORK_DIR}/mainline/firmware/firmware/aw88261_acf.bin" ]; then
    cp "${WORK_DIR}/mainline/firmware/firmware/aw88261_acf.bin" \
        "${INITRAMFS_DIR}/lib/firmware/aw88261_acf.bin"
fi

dropbearkey -t ed25519 -f "${INITRAMFS_DIR}/etc/dropbear/dropbear_ed25519_host_key" >/dev/null
echo "root:x:0:0:root:/root:/bin/sh" > "${INITRAMFS_DIR}/etc/passwd"
echo "root::0:0:99999:7:::" > "${INITRAMFS_DIR}/etc/shadow"
echo "/bin/sh" > "${INITRAMFS_DIR}/etc/shells"

cat > "${INITRAMFS_DIR}/init" <<'INITSCRIPT'
#!/bin/sh
export PATH=/bin:/sbin:/usr/bin:/usr/sbin

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /dev/pts /dev/shm /sys/kernel/config /mnt/modem /mnt/bt /mnt/pstore /newroot /sysroot /tmp /run
mount -t tmpfs tmpfs /dev/shm 2>/dev/null || true
mount -t devpts devpts /dev/pts
mount -t configfs none /sys/kernel/config 2>/dev/null || true
mount -t pstore pstore /mnt/pstore 2>/dev/null || true

# 1. Bring up USB RNDIS gadget (172.16.42.1/24) first so console is always reachable
G=/sys/kernel/config/usb_gadget/g1
if [ -d /sys/kernel/config/usb_gadget ]; then
  mkdir -p "$G"
  echo 0x18d1 > "$G/idVendor"
  echo 0x4ee7 > "$G/idProduct"
  mkdir -p "$G/strings/0x409"
  echo "rmx3081" > "$G/strings/0x409/serialnumber"
  echo "Realme" > "$G/strings/0x409/manufacturer"
  echo "RMX3081 Mainline Linux" > "$G/strings/0x409/product"
  mkdir -p "$G/configs/c.1/strings/0x409"
  echo "RNDIS" > "$G/configs/c.1/strings/0x409/configuration"
  mkdir -p "$G/functions/rndis.usb0"
  ln -sf "$G/functions/rndis.usb0" "$G/configs/c.1/" 2>/dev/null || true
  UDC=$(ls /sys/class/udc | head -n 1)
  [ -n "$UDC" ] && echo "$UDC" > "$G/UDC"
fi

sleep 1
ip link set lo up
ip link set usb0 up 2>/dev/null || true
ip addr add 172.16.42.1/24 dev usb0 2>/dev/null || true

# 2. Populate /dev/disk/by-partlabel (handles async UFS LUN ordering safely)
mkdir -p /dev/disk/by-partlabel
for _t in 1 2 3 4 5; do
  for u in /sys/class/block/sd*/uevent; do
    [ -f "$u" ] || continue
    P=$(sed -n 's/^PARTNAME=//p' "$u")
    D=$(sed -n 's/^DEVNAME=//p' "$u")
    [ -n "$P" ] && [ -n "$D" ] && ln -sf "/dev/$D" "/dev/disk/by-partlabel/$P"
  done
  [ -b /dev/disk/by-partlabel/modem ] && break
  sleep 1
done

MODEM_DEV=/dev/disk/by-partlabel/modem
[ -b "$MODEM_DEV" ] || MODEM_DEV=/dev/sde4
if [ -b "$MODEM_DEV" ]; then
  mount -o ro "$MODEM_DEV" /mnt/modem 2>/dev/null || true
  for f in /mnt/modem/image/modem.* /mnt/modem/image/modemr.jsn /mnt/modem/image/modemuw.jsn \
           /mnt/modem/image/wlanmdsp.mbn /mnt/modem/image/mba.mbn \
           /mnt/modem/image/adsp.* /mnt/modem/image/adspr.jsn /mnt/modem/image/adsps.jsn /mnt/modem/image/adspua.jsn \
           /mnt/modem/image/venus.*; do
    [ -e "$f" ] && ln -sf "$f" "/lib/firmware/qcom/sm7125/realme/rmx3081/$(basename "$f")"
  done
  ln -sf /mnt/modem/image/modemr.jsn /lib/firmware/modemr.jsn 2>/dev/null || true
  ln -sf /mnt/modem/image/wlanmdsp.mbn /lib/firmware/wlanmdsp.mbn 2>/dev/null || true
  if [ ! -e /lib/firmware/ath10k/WCN3990/hw1.0/board.bin ] && [ -e /mnt/modem/image/bdwlan.bin ]; then
    ln -sf /mnt/modem/image/bdwlan.bin /lib/firmware/ath10k/WCN3990/hw1.0/board.bin
  fi
fi

BT_DEV=/dev/disk/by-partlabel/bluetooth
[ -b "$BT_DEV" ] || BT_DEV=/dev/sde5
if [ -b "$BT_DEV" ]; then
  mount -o ro "$BT_DEV" /mnt/bt 2>/dev/null || true
  for f in /mnt/bt/image/crbtfw* /mnt/bt/image/crnv*; do
    [ -e "$f" ] && ln -sf "$f" "/lib/firmware/qca/$(basename "$f")"
  done
fi

# 3. Start Qualcomm QRTR userspace services, AW88261, rmtfs_mem, and remoteprocs
qrtr-ns -f >/var/log/qrtr-ns.log 2>&1 &
sleep 1
tqftpserv >/var/log/tqftpserv.log 2>&1 &
pd-mapper >/var/log/pd-mapper.log 2>&1 &
[ -f /lib/modules/snd-soc-aw88395-lib.ko ] && insmod /lib/modules/snd-soc-aw88395-lib.ko >>/var/log/aw88261_insmod.log 2>&1 || true
[ -f /lib/modules/snd-soc-aw88261.ko ] && insmod /lib/modules/snd-soc-aw88261.ko >>/var/log/aw88261_insmod.log 2>&1 || true
[ -f /lib/modules/rmtfs_mem.ko ] && insmod /lib/modules/rmtfs_mem.ko >>/var/log/rmtfs_mem_insmod.log 2>&1 || true
if [ -e /dev/qcom_rmtfs_mem1 ] && [ -x /usr/bin/rmtfs -o -x /usr/sbin/rmtfs ]; then
  rmtfs -P -r -s >/var/log/rmtfs.log 2>&1 &
fi
[ -w /sys/class/remoteproc/remoteproc0/state ] && echo start > /sys/class/remoteproc/remoteproc0/state 2>/dev/null || true
[ -w /sys/class/remoteproc/remoteproc1/state ] && echo start > /sys/class/remoteproc/remoteproc1/state 2>/dev/null || true

# 4. Primary rootfs: internal UFS (dual-boot PARTLABEL=ubuntu, then userdata, then /dev/sda10)
BOOTED=0
for ROOT_CAND in /dev/disk/by-partlabel/ubuntu /dev/disk/by-partlabel/userdata /dev/sda10; do
  if [ -b "$ROOT_CAND" ] && mount -o rw,relatime "$ROOT_CAND" /sysroot 2>/dev/null; then
    if [ -x /sysroot/sbin/init ]; then
      BOOTED=1
      break
    fi
    umount /sysroot 2>/dev/null || true
  fi
done

# Fallback rootfs: microSD (/dev/mmcblk2p1 root or /dev/mmcblk2p1/ubuntu)
if [ "$BOOTED" = "0" ]; then
  for _i in 1 2 3 4 5; do
    [ -b /dev/mmcblk2p1 ] && break
    sleep 1
  done
  if [ -b /dev/mmcblk2p1 ] && mount -o rw,relatime /dev/mmcblk2p1 /newroot 2>/dev/null; then
    if [ -x /newroot/sbin/init ]; then
      mount --move /newroot /sysroot
      BOOTED=1
    elif [ -x /newroot/ubuntu/sbin/init ]; then
      mount --bind /newroot/ubuntu /sysroot
      BOOTED=1
    fi
  fi
fi

# Wait briefly for wlan0 before switch_root tears down initramfs tmpfs
for _w in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  [ -d /sys/class/net/wlan0 ] && break
  sleep 1
done

if [ "$BOOTED" = "1" ]; then
  mkdir -p /sysroot/lib/firmware/qcom/sm7125/realme/rmx3081 /sysroot/lib/firmware/qca /sysroot/lib/firmware/ath10k /sysroot/mnt/modem /sysroot/mnt/bt /sysroot/run
  cp -a /lib/firmware/* /sysroot/lib/firmware/ 2>/dev/null || true
  mount --move /mnt/modem /sysroot/mnt/modem 2>/dev/null || true
  mount --move /mnt/bt /sysroot/mnt/bt 2>/dev/null || true
  mount --move /proc /sysroot/proc
  mount --move /sys /sysroot/sys
  mount --move /dev /sysroot/dev
  exec switch_root /sysroot /sbin/init
fi

# Emergency rescue shell over USB RNDIS SSH (172.16.42.1)
dropbear -B -E -R -p 22 >/var/log/dropbear.log 2>&1 &
exec /bin/sh
INITSCRIPT
chmod +x "${INITRAMFS_DIR}/init"

(cd "$INITRAMFS_DIR" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "${WORK_DIR}/mainline/images/initramfs.cpio.gz")

# 7. Pack Android Boot Image v2 and sign with AVB
echo "==> Packing Android Boot Image v2 -> ${BOOT_IMG_OUT}"
python3 "${WORK_DIR}/build/mkbootimg.py" \
    --kernel "${WORK_DIR}/mainline/images/Image.gz" \
    --ramdisk "${WORK_DIR}/mainline/images/initramfs.cpio.gz" \
    --dtb "${WORK_DIR}/mainline/images/sm7125-realme-rmx3081-15slots.dtb" \
    --output "$BOOT_IMG_OUT"

KEY="${WORK_DIR}/build/testkey_rsa2048.pem"
if [ ! -f "$KEY" ]; then
    echo "==> Generating local dev AVB key (${KEY})"
    bash "${WORK_DIR}/build/generate_testkey.sh"
fi

echo "==> Signing boot image with AVB (SHA256_RSA2048, partition_size=${BOOT_PART_SIZE})"
python3 "${WORK_DIR}/build/avbtool.py" add_hash_footer \
    --image "$BOOT_IMG_OUT" \
    --partition_name boot \
    --partition_size "$BOOT_PART_SIZE" \
    --key "$KEY" \
    --algorithm SHA256_RSA2048

echo ""
echo "==> Build complete:"
sha256sum "$BOOT_IMG_OUT" "$MOD_TAR"
ls -lh "$BOOT_IMG_OUT" "$MOD_TAR"

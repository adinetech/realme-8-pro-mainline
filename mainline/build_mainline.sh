#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

LINUX_DIR="/src/linux"
OUT_DIR="/src/out_mainline"
WORK_DIR="/work"

mkdir -p "$OUT_DIR"

# 1. Install Layer 1 DTS and register in qcom Makefile
cp "$WORK_DIR/mainline/dts/sm7125-realme-rmx3081.dts" "$LINUX_DIR/arch/arm64/boot/dts/qcom/sm7125-realme-rmx3081.dts"
if ! grep -q "sm7125-realme-rmx3081.dtb" "$LINUX_DIR/arch/arm64/boot/dts/qcom/Makefile"; then
  echo 'dtb-$(CONFIG_ARCH_QCOM) += sm7125-realme-rmx3081.dtb' >> "$LINUX_DIR/arch/arm64/boot/dts/qcom/Makefile"
fi

# 2. Configure kernel (defconfig + sm7125.config + Layer 1 debug/USB-gadget/simplefb/pstore flags)
cd "$LINUX_DIR"
make O="$OUT_DIR" ARCH=arm64 defconfig
./scripts/kconfig/merge_config.sh -m -O "$OUT_DIR" "$OUT_DIR/.config" "$LINUX_DIR/arch/arm64/configs/sm7125.config"

cat > "$OUT_DIR/layer1.fragment" << 'EOF'
CONFIG_BLK_DEV_INITRD=y
CONFIG_RD_GZIP=y
CONFIG_DEVTMPFS=y
CONFIG_DEVTMPFS_MOUNT=y
CONFIG_FB=y
CONFIG_FB_SIMPLE=y
CONFIG_FRAMEBUFFER_CONSOLE=y
CONFIG_PSTORE=y
CONFIG_PSTORE_CONSOLE=y
CONFIG_PSTORE_PMSG=y
CONFIG_PSTORE_RAM=y
CONFIG_USB_GADGET=y
CONFIG_USB_DWC3=y
CONFIG_USB_DWC3_ULPI=y
CONFIG_USB_DWC3_QCOM=y
CONFIG_USB_CONFIGFS=y
CONFIG_USB_CONFIGFS_NCM=y
CONFIG_USB_CONFIGFS_RNDIS=y
CONFIG_USB_ETH=y
CONFIG_USB_ETH_RNDIS=y
CONFIG_USB_G_NCM=y
CONFIG_SCSI_UFSHCD=y
CONFIG_SCSI_UFSHCD_PLATFORM=y
CONFIG_SCSI_UFS_QCOM=y
CONFIG_PHY_QCOM_QMP=y
CONFIG_PHY_QCOM_QMP_UFS=y
CONFIG_PHY_QCOM_QUSB2=y
CONFIG_KEYBOARD_GPIO=y
CONFIG_INPUT_PM8941_PWRKEY=y
EOF

./scripts/kconfig/merge_config.sh -m -O "$OUT_DIR" "$OUT_DIR/.config" "$OUT_DIR/layer1.fragment"
make O="$OUT_DIR" ARCH=arm64 olddefconfig

# 3. Compile DTB first to catch any DTS issues fast
echo "=== Compiling sm7125-realme-rmx3081.dtb ==="
make -j"$(nproc)" O="$OUT_DIR" ARCH=arm64 qcom/sm7125-realme-rmx3081.dtb

# 4. Compile Image.gz
echo "=== Compiling Mainline Linux Image.gz ==="
make -j"$(nproc)" O="$OUT_DIR" ARCH=arm64 Image.gz

# 5. Append DTB -> Image.gz-dtb
mkdir -p "$WORK_DIR/mainline/images"
cat "$OUT_DIR/arch/arm64/boot/Image.gz" \
    "$OUT_DIR/arch/arm64/boot/dts/qcom/sm7125-realme-rmx3081.dtb" \
    > "$WORK_DIR/mainline/images/Image.gz-dtb"

# 6. Build BusyBox + Dropbear USB-Ethernet (172.16.42.1/24) initramfs
INITRAMFS_DIR="/tmp/initramfs"
rm -rf "$INITRAMFS_DIR"
mkdir -p "$INITRAMFS_DIR"/{bin,sbin,etc/dropbear,proc,sys,dev,mnt/pstore,root/.ssh,usr/bin,usr/sbin,var/log,var/run,lib}

cp /bin/busybox "$INITRAMFS_DIR/bin/busybox"
for cmd in sh ash ls cat cp mv rm mkdir mount umount ip ifconfig route sleep dmesg ps kill grep sed awk chmod chown ln mknod switch_root udhcpd telnetd; do
  ln -sf busybox "$INITRAMFS_DIR/bin/$cmd"
done

# Copy dropbear + its shared libs
cp /usr/sbin/dropbear "$INITRAMFS_DIR/usr/sbin/dropbear"
cp /usr/bin/dropbearkey "$INITRAMFS_DIR/usr/bin/dropbearkey"
ldd /usr/sbin/dropbear | awk '{if ($3 ~ /^\//) print $3; else if ($1 ~ /^\//) print $1}' | sort -u | while read -r lib; do
  mkdir -p "$INITRAMFS_DIR$(dirname "$lib")"
  cp -L "$lib" "$INITRAMFS_DIR$lib"
done

# Pre-generate host key so Dropbear starts instantly on boot
dropbearkey -t ed25519 -f "$INITRAMFS_DIR/etc/dropbear/dropbear_ed25519_host_key" >/dev/null
echo "root:x:0:0:root:/root:/bin/sh" > "$INITRAMFS_DIR/etc/passwd"
echo "root::0:0:99999:7:::" > "$INITRAMFS_DIR/etc/shadow"
echo "/bin/sh" > "$INITRAMFS_DIR/etc/shells"

cat > "$INITRAMFS_DIR/init" << 'INITSCRIPT'
#!/bin/sh
export PATH=/bin:/sbin:/usr/bin:/usr/sbin

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /dev/pts /sys/kernel/config
mount -t devpts devpts /dev/pts
mount -t configfs none /sys/kernel/config 2>/dev/null || true
mount -t pstore pstore /mnt/pstore 2>/dev/null || true

# Bring up USB ConfigFS NCM + RNDIS gadget at 172.16.42.1/24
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
  echo "NCM+RNDIS" > "$G/configs/c.1/strings/0x409/configuration"
  mkdir -p "$G/functions/ncm.usb0" "$G/functions/rndis.usb0"
  ln -sf "$G/functions/ncm.usb0" "$G/configs/c.1/" 2>/dev/null || true
  ln -sf "$G/functions/rndis.usb0" "$G/configs/c.1/" 2>/dev/null || true
  UDC=$(ls /sys/class/udc | head -n 1)
  [ -n "$UDC" ] && echo "$UDC" > "$G/UDC"
fi

sleep 1
ip link set lo up
ip link set usb0 up 2>/dev/null || true
ip addr add 172.16.42.1/24 dev usb0 2>/dev/null || true

# Start Dropbear SSH (allow blank root password for emergency bringup)
dropbear -B -E -R -p 22 >/var/log/dropbear.log 2>&1 &

echo "RMX3081 Mainline Layer 1 Ready (USB 172.16.42.1)" > /dev/tty0 2>/dev/null || true
exec /bin/sh
INITSCRIPT
chmod +x "$INITRAMFS_DIR/init"

(cd "$INITRAMFS_DIR" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "$WORK_DIR/mainline/images/initramfs.cpio.gz")

ls -lh "$WORK_DIR/mainline/images/Image.gz-dtb" "$WORK_DIR/mainline/images/initramfs.cpio.gz"

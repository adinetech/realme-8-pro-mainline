#!/usr/bin/env bash
set -euo pipefail

LINUX_DIR="/src/linux"
OUT_DIR="/src/out_mainline"
WORK_DIR="/work"

# 1. Sync Layer 2 DTS + stubs
cp "$WORK_DIR/mainline/dts/sm7125-realme-rmx3081.dts" "$LINUX_DIR/arch/arm64/boot/dts/qcom/sm7125-realme-rmx3081.dts"
cp "$WORK_DIR/mainline/dts/abl_compat_stubs.dtsi" "$LINUX_DIR/arch/arm64/boot/dts/qcom/abl_compat_stubs.dtsi"

# Apply local kernel patches idempotently. A reverse dry-run succeeds only
# when the patch is already present.
for p in "$WORK_DIR"/mainline/patches/*.patch; do
	[ -f "$p" ] || continue
	if patch -d "$LINUX_DIR" -p1 -R --dry-run < "$p" >/dev/null 2>&1; then
		echo "patch already applied: $(basename "$p")"
	else
		patch -d "$LINUX_DIR" -p1 < "$p"
	fi
done

# 2. Enable Layer 2 Wi-Fi + Bluetooth + Layer 9 USB networking/firmware
cd "$LINUX_DIR"
cat > "$OUT_DIR/layer2.fragment" << 'EOF'
CONFIG_FW_LOADER=y
CONFIG_CFG80211=y
CONFIG_MAC80211=y
# Layer 9: MediaTek MT7601U USB Wi-Fi and ASIX AX88179/AX88178A Ethernet
CONFIG_MT7601U=y
CONFIG_USB_NET_AX88179_178A=y
CONFIG_POWER_SEQUENCING=y
CONFIG_NVMEM=y
CONFIG_REMOTEPROC=y
CONFIG_QCOM_SMEM=y
CONFIG_QCOM_AOSS_QMP=y
CONFIG_QCOM_SYSMON=y
CONFIG_QCOM_MDT_LOADER=y
CONFIG_RPMSG=y
CONFIG_RPMSG_QCOM_SMD=y
CONFIG_RPMSG_QCOM_GLINK=y
CONFIG_RPMSG_QCOM_GLINK_SMEM=y
CONFIG_QCOM_RPROC_COMMON=y
CONFIG_QCOM_Q6V5_COMMON=y
CONFIG_QCOM_Q6V5_ADSP=y
CONFIG_QCOM_Q6V5_MSS=y
CONFIG_QCOM_Q6V5_PAS=y
CONFIG_QCOM_WCNSS_CTRL=y
CONFIG_QRTR=y
CONFIG_QRTR_SMD=y
CONFIG_QRTR_TUN=y
CONFIG_QRTR_MHI=y
CONFIG_ATH10K=y
CONFIG_ATH10K_SNOC=y
CONFIG_SERIAL_DEV_BUS=y
CONFIG_SERIAL_DEV_CTRL_TTYPORT=y
CONFIG_BT=y
CONFIG_BT_HCIUART=y
CONFIG_BT_HCIUART_QCA=y
CONFIG_RFKILL=y
CONFIG_DRM_PANEL_SAMSUNG_AMS643XY01=y
CONFIG_TOUCHSCREEN_GOODIX=y
CONFIG_TOUCHSCREEN_EDT_FT5X06=y
CONFIG_FONT_TER16x32=y
CONFIG_BATTERY_QCOM_QG=y
CONFIG_QCOM_SPMI_ADC5=y
CONFIG_QCOM_SPMI_ADC_TM5=y
CONFIG_NVMEM_SPMI_SDAM=y
CONFIG_RTC_DRV_PM8XXX=y
CONFIG_QCOM_APR=y
CONFIG_SND_SOC_QCOM=y
CONFIG_SND_SOC_QCOM_COMMON=y
CONFIG_SND_SOC_QCOM_SDW=y
CONFIG_SND_SOC_QDSP6=y
CONFIG_SND_SOC_QDSP6_COMMON=y
CONFIG_SND_SOC_QDSP6_CORE=y
CONFIG_SND_SOC_QDSP6_AFE=y
CONFIG_SND_SOC_QDSP6_AFE_DAI=y
CONFIG_SND_SOC_QDSP6_AFE_CLOCKS=y
CONFIG_SND_SOC_QDSP6_ADM=y
CONFIG_SND_SOC_QDSP6_ROUTING=y
CONFIG_SND_SOC_QDSP6_ASM=y
CONFIG_SND_SOC_QDSP6_ASM_DAI=y
CONFIG_SND_SOC_SM8250=y
CONFIG_SND_SOC_LPASS_MACRO_COMMON=y
CONFIG_SND_SOC_LPASS_RX_MACRO=y
CONFIG_SND_SOC_LPASS_TX_MACRO=y
CONFIG_SND_SOC_LPASS_VA_MACRO=y
CONFIG_SND_SOC_WCD937X=y
CONFIG_SND_SOC_WCD937X_SDW=y
CONFIG_SOUNDWIRE=y
CONFIG_SOUNDWIRE_QCOM=y
CONFIG_REGMAP_SOUNDWIRE=y
CONFIG_INPUT_PM8XXX_VIBRATOR=y
CONFIG_BT_BNEP=y
CONFIG_BRIDGE=y
CONFIG_QCOM_SPMI_TEMP_ALARM=y
CONFIG_USB_HID=y
CONFIG_HID_GENERIC=y
CONFIG_LEDS_QCOM_LPG=y
CONFIG_LEDS_CLASS_MULTICOLOR=y
CONFIG_QCOM_PBS=y
CONFIG_PWM=y
# Layer 7: camera (PM8008 power, CCI, CAMSS, HI846)
CONFIG_MFD_QCOM_PM8008=y
CONFIG_REGULATOR_QCOM_PM8008=y
CONFIG_I2C_QCOM_CCI=y
CONFIG_MEDIA_SUPPORT=y
CONFIG_VIDEO_DEV=y
CONFIG_V4L2_FWNODE=y
CONFIG_VIDEO_QCOM_CAMSS=y
CONFIG_VIDEO_HI846=y
# Layer 12: AW88261 bottom loudspeaker on i2c0 + GPI DMA
CONFIG_QCOM_GPI_DMA=y
CONFIG_SND_SOC_AW88261=m
EOF

./scripts/kconfig/merge_config.sh -m -O "$OUT_DIR" "$OUT_DIR/.config" "$OUT_DIR/layer2.fragment"
./scripts/config --file "$OUT_DIR/.config" -e POWER_SEQUENCING -e QCOM_MDT_LOADER -e RPMSG_QCOM_SMD -e RPMSG_QCOM_GLINK_SMEM -e QCOM_RPROC_COMMON -e QCOM_Q6V5_COMMON -e QCOM_Q6V5_ADSP -e QCOM_Q6V5_MSS -e QCOM_Q6V5_PAS -e QRTR -e QRTR_SMD -e QRTR_TUN -e ATH10K -e ATH10K_SNOC -e SERIAL_DEV_BUS -e BT -e BT_HCIUART -e BT_HCIUART_QCA -e DRM_PANEL_SAMSUNG_AMS643XY01 -e TOUCHSCREEN_GOODIX -e TOUCHSCREEN_EDT_FT5X06 -e FONT_TER16x32 -e BATTERY_QCOM_QG -e QCOM_SPMI_ADC5 -e QCOM_SPMI_ADC_TM5 -e NVMEM_SPMI_SDAM -e RTC_DRV_PM8XXX -e QCOM_APR -e SND_SOC_QCOM -e SND_SOC_QCOM_COMMON -e SND_SOC_QCOM_SDW -e SND_SOC_QDSP6 -e SND_SOC_QDSP6_COMMON -e SND_SOC_QDSP6_CORE -e SND_SOC_QDSP6_AFE -e SND_SOC_QDSP6_AFE_DAI -e SND_SOC_QDSP6_AFE_CLOCKS -e SND_SOC_QDSP6_ADM -e SND_SOC_QDSP6_ROUTING -e SND_SOC_QDSP6_ASM -e SND_SOC_QDSP6_ASM_DAI -e SND_SOC_SM8250 -e SND_SOC_LPASS_MACRO_COMMON -e SND_SOC_LPASS_RX_MACRO -e SND_SOC_LPASS_TX_MACRO -e SND_SOC_LPASS_VA_MACRO -e SND_SOC_WCD937X -e SND_SOC_WCD937X_SDW -e SOUNDWIRE -e SOUNDWIRE_QCOM -e REGMAP_SOUNDWIRE -e INPUT_PM8XXX_VIBRATOR -e BT_BNEP -e BRIDGE -e QCOM_SPMI_TEMP_ALARM -e USB_HID -e HID_GENERIC -m QCOM_RMTFS_MEM
./scripts/config --file "$OUT_DIR/.config" \
	-e MT7601U -e USB_NET_AX88179_178A \
	-e MFD_QCOM_PM8008 -e REGULATOR_QCOM_PM8008 \
	-e I2C_QCOM_CCI -e MEDIA_SUPPORT -e VIDEO_DEV -e V4L2_FWNODE \
	-e VIDEO_QCOM_CAMSS -e VIDEO_HI846 \
	-e QCOM_GPI_DMA -m SND_SOC_AW88261
make O="$OUT_DIR" ARCH=arm64 olddefconfig
grep -E "^CONFIG_(ATH10K_SNOC|BT_HCIUART|QRTR_SMD|QCOM_RMTFS_MEM|CFG80211|MAC80211|MT7601U|USB_NET_AX88179_178A|FW_LOADER)=" "$OUT_DIR/.config"

# 3. Compile DTB with -@ (and pack 15 slots) + incremental Image.gz + rmtfs_mem.ko
make -j"$(nproc)" O="$OUT_DIR" ARCH=arm64 DTC_FLAGS="-@" qcom/sm7125-realme-rmx3081.dtb
make -j"$(nproc)" O="$OUT_DIR" ARCH=arm64 Image.gz modules
mkdir -p "$WORK_DIR/mainline/images/modules"
cp "$OUT_DIR/drivers/soc/qcom/rmtfs_mem.ko" "$WORK_DIR/mainline/images/modules/rmtfs_mem.ko"

# Build the out-of-tree PM6150 SMB5 charger helper against this kernel.
# Use a scratch build directory so no .o/.ko artifacts land in the source tree.
PM6150_SRC="$WORK_DIR/mainline/modules/pm6150_chgr_minimal"
PM6150_BUILD="/tmp/pm6150_chgr_minimal"
rm -rf "$PM6150_BUILD"
mkdir -p "$PM6150_BUILD"
cp "$PM6150_SRC/Makefile" "$PM6150_SRC/pm6150_chgr_minimal.c" "$PM6150_BUILD/"
make -C "$LINUX_DIR" O="$OUT_DIR" ARCH=arm64 M="$PM6150_BUILD" modules
cp "$PM6150_BUILD/pm6150_chgr_minimal.ko" "$WORK_DIR/mainline/images/modules/pm6150_chgr_minimal.ko"

# Build the RMX3081 battery status shim used by UPower.
STATUS_SRC="$WORK_DIR/mainline/modules/rmx3081_battery_status"
STATUS_BUILD="/tmp/rmx3081_battery_status"
rm -rf "$STATUS_BUILD"
mkdir -p "$STATUS_BUILD"
cp "$STATUS_SRC/Makefile" "$STATUS_SRC/rmx3081_battery_status.c" "$STATUS_BUILD/"
make -C "$LINUX_DIR" O="$OUT_DIR" ARCH=arm64 M="$STATUS_BUILD" modules
cp "$STATUS_BUILD/rmx3081_battery_status.ko" "$WORK_DIR/mainline/images/modules/rmx3081_battery_status.ko"

cp "$OUT_DIR/arch/arm64/boot/Image.gz" "$WORK_DIR/mainline/images/Image.gz"
python3 - << 'PY'
from pathlib import Path
dtb = Path("/src/out_mainline/arch/arm64/boot/dts/qcom/sm7125-realme-rmx3081.dtb").read_bytes()
Path("/work/mainline/images/sm7125-realme-rmx3081-15slots.dtb").write_bytes(dtb * 15)
PY

# 4. Build initramfs with Dropbear + wpa_supplicant + iw + Wi-Fi firmware
INITRAMFS_DIR="/tmp/initramfs"
rm -rf "$INITRAMFS_DIR"
mkdir -p "$INITRAMFS_DIR"/{bin,sbin,etc/dropbear,proc,sys,dev,tmp,mnt/pstore,mnt/modem,mnt/bt,root/.ssh,usr/bin,usr/sbin,var/log,var/run,lib/modules,lib/firmware/qcom/sm7125/realme/rmx3081}
cp "$WORK_DIR/mainline/images/modules/rmtfs_mem.ko" "$INITRAMFS_DIR/lib/modules/rmtfs_mem.ko"
cp "$WORK_DIR/mainline/images/modules/pm6150_chgr_minimal.ko" "$INITRAMFS_DIR/lib/modules/pm6150_chgr_minimal.ko"
cp "$WORK_DIR/mainline/images/modules/rmx3081_battery_status.ko" "$INITRAMFS_DIR/lib/modules/rmx3081_battery_status.ko"

cp /bin/busybox "$INITRAMFS_DIR/bin/busybox"
for cmd in sh ash ls cat cp mv rm mkdir mount umount ip ifconfig route sleep dmesg ps kill grep sed awk chmod chown ln mknod switch_root udhcpc udhcpd telnetd insmod lsmod rmmod timeout losetup chroot df; do
  ln -sf busybox "$INITRAMFS_DIR/bin/$cmd"
done

copy_bin_libs() {
  local bin="$1"
  local dst="$2"
  mkdir -p "$INITRAMFS_DIR$(dirname "$dst")"
  cp "$bin" "$INITRAMFS_DIR$dst"
  ldd "$bin" | awk '{if ($3 ~ /^\//) print $3; else if ($1 ~ /^\//) print $1}' | sort -u | while read -r lib; do
    mkdir -p "$INITRAMFS_DIR$(dirname "$lib")"
    cp -L "$lib" "$INITRAMFS_DIR$lib"
  done
}

copy_bin_libs /usr/sbin/dropbear /usr/sbin/dropbear
copy_bin_libs /usr/bin/dropbearkey /usr/bin/dropbearkey
copy_bin_libs /sbin/wpa_supplicant /sbin/wpa_supplicant
copy_bin_libs /sbin/iw /sbin/iw
copy_bin_libs /usr/sbin/rfkill /usr/sbin/rfkill
# Early firmware fallback: the persistent rootfs copies supersede this file.
if [ -f "$WORK_DIR/mainline/firmware/linux-firmware/mt7601u.bin" ]; then
	cp "$WORK_DIR/mainline/firmware/linux-firmware/mt7601u.bin" "$INITRAMFS_DIR/lib/firmware/mt7601u.bin"
else
	curl --connect-timeout 5 --max-time 30 --fail --location \
		"https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/mediatek/mt7601u.bin" \
		-o "$INITRAMFS_DIR/lib/firmware/mt7601u.bin"
fi
echo '4511b1d840e22aea2bf5fdca419c91c0d94cbfb291b9ac4f8be6d9100d1a7046  /tmp/initramfs/lib/firmware/mt7601u.bin' | sha256sum -c -
for qbin in /usr/bin/qrtr-ns /usr/bin/qrtr-lookup /usr/bin/rmtfs /usr/sbin/rmtfs /usr/bin/tqftpserv /usr/sbin/tqftpserv /usr/bin/pd-mapper /usr/sbin/pd-mapper; do
  [ -x "$qbin" ] && copy_bin_libs "$qbin" "$qbin"
done

# Bundle WCN3990 Wi-Fi & BT firmware + Adreno 618 GPU/GMU/ZAP firmware
cp -R /opt/fw/* "$INITRAMFS_DIR/lib/firmware/"
if [ -f "$WORK_DIR/mainline/firmware/firmware_mnt/image/bdwlan.bin" ]; then
  cp "$WORK_DIR/mainline/firmware/firmware_mnt/image/bdwlan.bin" "$INITRAMFS_DIR/lib/firmware/ath10k/WCN3990/hw1.0/board.bin"
fi
for gfw in a618_gmu.bin a630_gmu.bin a630_sqe.fw; do
  [ -f "$WORK_DIR/mainline/firmware/firmware/$gfw" ] && cp "$WORK_DIR/mainline/firmware/firmware/$gfw" "$INITRAMFS_DIR/lib/firmware/qcom/$gfw"
done
for zfw in a615_zap.mdt a615_zap.b00 a615_zap.b01 a615_zap.b02; do
  [ -f "$WORK_DIR/mainline/firmware/firmware/$zfw" ] && cp "$WORK_DIR/mainline/firmware/firmware/$zfw" "$INITRAMFS_DIR/lib/firmware/qcom/sm7125/realme/rmx3081/$zfw"
done
[ -f "$WORK_DIR/mainline/firmware/firmware/a615_zap.elf" ] && cp "$WORK_DIR/mainline/firmware/firmware/a615_zap.elf" "$INITRAMFS_DIR/lib/firmware/qcom/sm7125/realme/rmx3081/a615_zap.mbn"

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
mkdir -p /dev/pts /dev/shm /sys/kernel/config
mount -t tmpfs tmpfs /dev/shm 2>/dev/null || true
mount -t devpts devpts /dev/pts
mount -t configfs none /sys/kernel/config 2>/dev/null || true
mount -t pstore pstore /mnt/pstore 2>/dev/null || true

# Load the PM6150 SMB5 charger helper (non-fatal if the module is absent)
if [ -f /lib/modules/pm6150_chgr_minimal.ko ]; then
  for _i in 1 2 3 4 5; do
    insmod /lib/modules/pm6150_chgr_minimal.ko enable_writes=1 reassert_period_ms=1000 term_capacity=100 >>/var/log/pm6150_chgr_insmod.log 2>&1 && break
    sleep 1
  done
fi
if [ -f /lib/modules/rmx3081_battery_status.ko ]; then
  for _i in 1 2 3 4 5; do
    insmod /lib/modules/rmx3081_battery_status.ko >>/var/log/rmx3081_battery_status_insmod.log 2>&1 && break
    sleep 1
  done
fi

# 1. Bring up USB RNDIS gadget + Dropbear SSH FIRST so we never lose console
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
dropbear -B -E -R -p 22 >/var/log/dropbear.log 2>&1 &

# 2. Create /dev/disk/by-partlabel symlinks & mount UFS modem (/dev/sde4) and bluetooth (/dev/sde5) read-only
mkdir -p /dev/disk/by-partlabel
for u in /sys/class/block/sd*/uevent; do
  P=$(sed -n 's/^PARTNAME=//p' "$u")
  D=$(sed -n 's/^DEVNAME=//p' "$u")
  [ -n "$P" ] && [ -n "$D" ] && ln -sf "/dev/$D" "/dev/disk/by-partlabel/$P"
done
if [ -b /dev/sde4 ]; then
  mount -o ro /dev/sde4 /mnt/modem 2>/dev/null || true
  for f in /mnt/modem/image/modem.* /mnt/modem/image/modemr.jsn /mnt/modem/image/modemuw.jsn /mnt/modem/image/wlanmdsp.mbn /mnt/modem/image/mba.mbn /mnt/modem/image/adsp.* /mnt/modem/image/adspr.jsn /mnt/modem/image/adsps.jsn /mnt/modem/image/adspua.jsn; do
    [ -e "$f" ] && ln -sf "$f" "/lib/firmware/qcom/sm7125/realme/rmx3081/$(basename "$f")"
  done
  ln -sf /mnt/modem/image/modemr.jsn /lib/firmware/modemr.jsn 2>/dev/null || true
  ln -sf /mnt/modem/image/wlanmdsp.mbn /lib/firmware/wlanmdsp.mbn 2>/dev/null || true
fi
if [ -b /dev/sde5 ]; then
  mount -o ro /dev/sde5 /mnt/bt 2>/dev/null || true
  for f in /mnt/bt/image/crbtfw* /mnt/bt/image/crnv*; do
    [ -e "$f" ] && ln -sf "$f" "/lib/firmware/qca/$(basename "$f")"
  done
fi

# 3. Start Qualcomm QRTR userspace services, rmtfs_mem, and remoteprocs (modem + adsp)
mkdir -p /tmp
qrtr-ns -f >/var/log/qrtr-ns.log 2>&1 &
sleep 1
tqftpserv >/var/log/tqftpserv.log 2>&1 &
pd-mapper >/var/log/pd-mapper.log 2>&1 &
if [ -f /lib/modules/rmtfs_mem.ko ]; then
  insmod /lib/modules/rmtfs_mem.ko >>/var/log/rmtfs_mem_insmod.log 2>&1 || true
fi
if [ -e /dev/qcom_rmtfs_mem1 ] && [ -x /usr/bin/rmtfs -o -x /usr/sbin/rmtfs ]; then
  rmtfs -P -r -s >/var/log/rmtfs.log 2>&1 &
fi
(
  sleep 1
  [ -w /sys/class/remoteproc/remoteproc0/state ] && echo start > /sys/class/remoteproc/remoteproc0/state 2>/dev/null || true
  [ -w /sys/class/remoteproc/remoteproc1/state ] && echo start > /sys/class/remoteproc/remoteproc1/state 2>/dev/null || true
) >/var/log/remoteproc-boot.log 2>&1 &

# 4. Auto-launch Wayland desktop (Sway) from microSD (/dev/mmcblk2p1) first, fallback to loop rootfs on /dev/sda6 (cache)
mkdir -p /mnt/cache /newroot /run
for _i in 1 2 3; do
  [ -b /dev/mmcblk2p1 ] && break
  sleep 1
done
ROOT_OK=0
if [ -b /dev/mmcblk2p1 ] && mount /dev/mmcblk2p1 /newroot 2>/dev/null; then
  ROOT_OK=1
else
  mount /dev/sda6 /mnt/cache 2>/dev/null || true
  if [ -f /mnt/cache/pmos-rmx3081.img ] && mount -o loop /mnt/cache/pmos-rmx3081.img /newroot 2>/dev/null; then
    ROOT_OK=1
  fi
fi
if [ "$ROOT_OK" = "1" ]; then
  mount --bind /dev /newroot/dev
  mount --bind /dev/pts /newroot/dev/pts
  mount --bind /proc /newroot/proc
  mount --bind /sys /newroot/sys
  mount --bind /run /newroot/run
  chroot /newroot /usr/local/bin/start-wayland.sh >/var/log/wayland-boot.log 2>&1 &
fi

exec /bin/sh
INITSCRIPT
chmod +x "$INITRAMFS_DIR/init"

(cd "$INITRAMFS_DIR" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "$WORK_DIR/mainline/images/initramfs.cpio.gz")
ls -lh "$WORK_DIR/mainline/images/Image.gz" "$WORK_DIR/mainline/images/initramfs.cpio.gz"

#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/toolchains/clang-r383902/bin:/opt/toolchains/aarch64-linux-android-4.9/bin:$PATH"
echo "=== Toolchain Versions ==="
clang --version | head -n 2
aarch64-linux-android-ld --version | head -n 2

# Create clean case-sensitive ext4 working copy from android_kernel_realme_sm7125
if [ ! -d /src/kernel/.git ] || ! grep -q "SUBLEVEL = 357" /src/kernel/Makefile 2>/dev/null; then
  echo "=== Cloning android_kernel_realme_sm7125 into case-sensitive ext4 volume ==="
  rm -rf /src/kernel /src/out
  git clone --no-hardlinks /work/repos/android_kernel_realme_sm7125 /src/kernel
fi

cd /src/kernel

# Patch oppo_display -> oplus_display for stock RMX3081_11_F.10 userspace HAL compatibility
sed -i 's/#define OPPO_PANEL_NAME "oppo_display"/#define OPPO_PANEL_NAME "oplus_display"/' drivers/gpu/drm/msm/oplus/oppo_display_panel.h
sed -i 's/#define OPPO_PANEL_CLASS_NAME "oppo_display_class"/#define OPPO_PANEL_CLASS_NAME "oplus_display_class"/' drivers/gpu/drm/msm/oplus/oppo_display_panel.h
sed -i 's/kobject_create_and_add("oppo_display", kernel_kobj)/kobject_create_and_add("oplus_display", kernel_kobj)/' drivers/gpu/drm/msm/oplus/oppo_display_private_api.c

# Ensure '+' suffix on LOCALVERSION
echo "+" > .scmversion

mkdir -p /src/out
echo "=== Seeding .config from atoll_defconfig ==="
make -j"$(nproc)" O=/src/out \
  ARCH=arm64 \
  CC=clang \
  CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-android- \
  atoll_defconfig

echo "=== Merging unrestricted.fragment ==="
ARCH=arm64 ./scripts/kconfig/merge_config.sh -m -O /src/out /src/out/.config /work/build/unrestricted.fragment

echo "=== Running olddefconfig ==="
make -j"$(nproc)" O=/src/out \
  ARCH=arm64 \
  CC=clang \
  CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-android- \
  olddefconfig

echo "=== Verifying resulting .config ==="
python3 - << 'PY'
cfg = {}
with open("/src/out/.config") as f:
    for line in f:
        s = line.strip()
        if s.startswith("CONFIG_") and "=" in s:
            k, v = s.split("=", 1); cfg[k] = v
        elif s.startswith("# CONFIG_") and s.endswith(" is not set"):
            cfg[s[2:-11].strip()] = "n"

check_keys = [
    # Stock Oplus critical
    "CONFIG_LOCALVERSION", "CONFIG_MODVERSIONS", "CONFIG_MODULE_SIG", "CONFIG_MODULE_SIG_FORCE",
    "CONFIG_QCA_CLD_WLAN", "CONFIG_SND_SOC", "CONFIG_ARCH_ATOLL",
    "CONFIG_EROFS_FS", "CONFIG_EROFS_FS_ZIP", "CONFIG_F2FS_FS",
    "CONFIG_OPPO_FINGERPRINT_GOODIX_OPTICAL", "CONFIG_OPLUS_SM7125R_CHARGER", "CONFIG_TOUCHPANEL_FOCAL_FT3518",
    # Containers
    "CONFIG_PID_NS", "CONFIG_USER_NS", "CONFIG_IPC_NS", "CONFIG_UTS_NS", "CONFIG_NET_NS",
    "CONFIG_CGROUP_PIDS", "CONFIG_CGROUP_DEVICE", "CONFIG_CGROUP_NET_PRIO", "CONFIG_CGROUP_NET_CLASSID",
    "CONFIG_CFS_BANDWIDTH", "CONFIG_MEMCG_SWAP", "CONFIG_SYSVIPC", "CONFIG_POSIX_MQUEUE",
    "CONFIG_DEVPTS_MULTIPLE_INSTANCES", "CONFIG_DEVTMPFS", "CONFIG_DEVTMPFS_MOUNT",
    "CONFIG_OVERLAY_FS", "CONFIG_BINFMT_MISC", "CONFIG_KEYS", "CONFIG_KEY_DH_OPERATIONS",
    # Net / WG / BBR / eBPF
    "CONFIG_WIREGUARD", "CONFIG_TCP_CONG_BBR", "CONFIG_DEFAULT_BBR", "CONFIG_DEFAULT_TCP_CONG",
    "CONFIG_MACVLAN", "CONFIG_IPVLAN", "CONFIG_VXLAN", "CONFIG_VETH", "CONFIG_BRIDGE",
    "CONFIG_NF_TABLES", "CONFIG_IP6_NF_NAT", "CONFIG_IP6_NF_TARGET_MASQUERADE",
    "CONFIG_NETFILTER_XT_MATCH_ADDRTYPE", "CONFIG_NETFILTER_XT_MATCH_CGROUP", "CONFIG_NETFILTER_XT_TARGET_TPROXY",
    "CONFIG_BPF", "CONFIG_BPF_SYSCALL", "CONFIG_BPF_JIT", "CONFIG_BPF_JIT_ALWAYS_ON",
    "CONFIG_CGROUP_BPF", "CONFIG_NET_CLS_BPF", "CONFIG_NET_ACT_BPF",
    "CONFIG_IP_SET", "CONFIG_IP_SET_HASH_IP", "CONFIG_IP_SET_HASH_NET",
    # FS / ZRAM
    "CONFIG_BTRFS_FS", "CONFIG_SQUASHFS", "CONFIG_FUSE_FS", "CONFIG_CRYPTO_ZSTD",
    "CONFIG_CIFS", "CONFIG_CIFS_XATTR", "CONFIG_CIFS_POSIX",
    "CONFIG_NFS_FS", "CONFIG_NFS_V3", "CONFIG_NFS_V4", "CONFIG_BLK_DEV_NBD", "CONFIG_ZRAM",
    # USB / WiFi / IO / Mem
    "CONFIG_USB_CONFIGFS_MASS_STORAGE", "CONFIG_USB_CONFIGFS_NCM", "CONFIG_USB_CONFIGFS_RNDIS",
    "CONFIG_USB_CONFIGFS_ECM", "CONFIG_USB_CONFIGFS_ACM", "CONFIG_USB_CONFIGFS_F_HID", "CONFIG_USB_CONFIGFS_F_UVC",
    "CONFIG_USB_SERIAL", "CONFIG_USB_SERIAL_GENERIC", "CONFIG_USB_SERIAL_CH341", "CONFIG_USB_SERIAL_CP210X",
    "CONFIG_USB_SERIAL_FTDI_SIO", "CONFIG_USB_ACM",
    "CONFIG_CFG80211", "CONFIG_MAC80211", "CONFIG_MAC80211_MESH", "CONFIG_PACKET",
    "CONFIG_KSM", "CONFIG_PSI", "CONFIG_PSI_DEFAULT_DISABLED",
    "CONFIG_MQ_IOSCHED_KYBER", "CONFIG_IOSCHED_BFQ", "CONFIG_BFQ_GROUP_IOSCHED",
]
for k in check_keys:
    print(f"  {k:40s} = {cfg.get(k, 'ABSENT')}")
PY
cp /src/out/.config /work/build/final.config

# Installing Mainline Linux on Realme 8 Pro (`RMX3081`)

This guide walks you through running **Mainline Linux `7.4`** + **Ubuntu
Server `24.04 LTS`** on an unlocked **Realme 8 Pro (`RMX3081` / `SM7125`)** —
either in ~5 minutes using a prebuilt GitHub Release, or built completely from
source.

> [!WARNING]
> Unlocking your bootloader and flashing partitions can cause data loss.
> **Always back up your stock `boot` partition first** so you can return to
> Android in 10 seconds with `fastboot flash boot stock-boot.img`.

---

## Prerequisites

- **Realme 8 Pro (`RMX3081`)** with an **unlocked bootloader**
- A USB-C data cable + host PC with `adb` and `fastboot` (`android-platform-tools`)
- **Recommended (non-destructive):** a microSD card (`>= 8 GB`, formatted `ext4`)
  so you can boot Ubuntu without touching Android's internal `userdata` partition.
  *(Advanced users can alternatively install directly onto internal UFS `userdata` / `/dev/sda10` for `~200 MiB/s` I/O.)*

---

## Step 0 — Back Up Stock `boot` (and Extract Firmware if Building From Source)

Before flashing anything, pull a backup of your stock `boot` image (from TWRP
or a rooted Android shell):

```sh
adb shell "su -c 'dd if=/dev/block/by-name/boot of=/sdcard/stock-boot.img'"
adb pull /sdcard/stock-boot.img ./
```

If you plan to **build the kernel from source** (Option B below), also pull your
device's proprietary GPU/Wi-Fi firmware blobs while still in Android/TWRP:

```sh
./tools/extract-firmware.sh --adb
```

---

## Option A — Fast Install (~5 Minutes Using GitHub Releases)

### 1. Download the latest release assets

From the [GitHub Releases](https://github.com/adinetech/realme-8-pro-mainline/releases) page, download:
- `rmx3081-mainline-boot.img` (AVB-signed Linux `7.4` boot image)
- `modules-<krel>.tar.gz` (loadable modules for `qcom-venus`, SoundWire, Docker bridge/NAT, WireGuard — e.g. `modules-7.4.0-rc7-next-20261217-sm7125.tar.gz`)
- `SHA256SUMS.txt`

Verify checksums:

```sh
sha256sum -c SHA256SUMS.txt
```

### 2. Prepare an Ubuntu `24.04` arm64 rootfs on microSD

Build a clean Ubuntu `24.04` arm64 rootfs tarball with all RMX3081 daemons and
systemd services pre-installed (requires Docker/OrbStack):

```sh
# Copy the downloaded modules tarball into out/ so the rootfs script includes it
mkdir -p out && cp modules-*.tar.gz out/

docker run --rm --privileged --platform linux/arm64 \
  -v "$PWD:/work" ubuntu:24.04 bash /work/mainline/build_rootfs_ubuntu.sh
```

Format partition 1 of your microSD card as `ext4` and extract the rootfs:

```sh
# Replace /dev/sdX1 with your microSD partition!
sudo mkfs.ext4 -L rmx3081-root /dev/sdX1
sudo mkdir -p /mnt/rmx3081
sudo mount /dev/sdX1 /mnt/rmx3081
sudo tar --numeric-owner -xzf out/rmx3081-ubuntu-24.04-rootfs.tar.gz -C /mnt/rmx3081
sudo umount /mnt/rmx3081
```

*(Already have your own Ubuntu/Debian arm64 rootfs on microSD or `/dev/sda10`?
Just extract `modules-<krel>.tar.gz` into `/`, run `depmod -a <krel>`, and run `sudo ./tools/install.sh --with-oled --with-docker`!)*

### 3. Flash `boot` and boot into Mainline Linux

Insert the microSD card into the phone, reboot to fastboot (`Volume Down + Power` or `adb reboot bootloader`), and flash:

```sh
fastboot flash boot rmx3081-mainline-boot.img
fastboot reboot
```

> [!TIP]
> You can also test-boot without overwriting your stock `boot` partition first
> if your ABL supports it: `fastboot boot rmx3081-mainline-boot.img`.

### 4. Connect over USB SSH and configure Wi-Fi

Within ~15 seconds the phone enumerates a USB RNDIS Ethernet adapter at
**`172.16.42.1/24`**. Assign your PC's USB Ethernet interface `172.16.42.2/24`
and SSH in (default rootfs password: `rmx3081` — change it immediately):

```sh
ssh root@172.16.42.1
passwd
nmcli dev wifi connect "YOUR_SSID" password "YOUR_PASSWORD"
```

Verify everything is up:

```sh
systemctl is-system-running
rmx3081-pps-ctl status   # 40-48 W USB-PD PPS direct charge-pump daemon
rmx3081-vooc-ctl status  # Realme SuperVOOC / SuperDart (RT5125 + SC8541) daemon
rmx3081-rev-ctl status   # 15 W reverse USB-C powerbank guard (source / auto / sink)
```

---

## Option B — Build Everything From Source

### 1. Build the container image (once)

```sh
docker build --platform linux/arm64 -t rmx3081-mainline-builder mainline/
```

### 2. Extract device firmware blobs (from your phone)

```sh
./tools/extract-firmware.sh --adb
# Or from a local dump:
# ./tools/extract-firmware.sh --vendor-dir /path/to/vendor/firmware
```

### 3. Build kernel, 15-slot DTB, modules, initramfs, and AVB-signed `boot.img`

```sh
docker run --rm --platform linux/arm64 \
  -v "$PWD:/work" -v rmx3081_mainline_src:/src -w /work \
  rmx3081-mainline-builder bash /work/mainline/build_boot.sh
```

This produces:
- `out/rmx3081-mainline-boot.img` (Android Boot v2, AVB-signed with local `build/testkey_rsa2048.pem`)
- `out/modules-7.4.0-rc7-next-20261217-sm7125.tar.gz` (stripped loadable `.ko` modules for the rootfs)

### 4. Build the Ubuntu `24.04` rootfs & flash

Run Step 2–4 from **Option A** above using your freshly built `out/rmx3081-mainline-boot.img`!

---

## Installing Userspace Tools Only (Existing Ubuntu/Debian Rootfs)

On a phone already running Ubuntu/Debian with this kernel:

```sh
git clone https://github.com/adinetech/realme-8-pro-mainline.git
cd realme-8-pro-mainline

# Core daemons + systemd units (audio, battery guard, 48W PPS, 15W reverse USB-C, power button, NTP, udev, NetworkManager)
sudo ./tools/install.sh

# Optional: include headless 5-page OLED dashboard and Docker bridge/NAT drop-in
sudo ./tools/install.sh --with-oled --with-docker

# Uninstall cleanly (preserves /etc/rmx3081/*.json user tuning)
sudo ./tools/install.sh --uninstall
```

---

## Optional: Moving Rootfs to Internal UFS (`/dev/sda10` — ~200 MiB/s)

> [!CAUTION]
> Formatting `/dev/sda10` (`userdata`) **wipes Android user data** permanently.
> Only do this if this phone is dedicated to Linux.

The initramfs checks internal UFS `userdata` (`/dev/disk/by-partlabel/userdata`)
first and automatically falls back to microSD (`/dev/mmcblk2p1`) if `userdata`
does not contain `/sbin/init`. To migrate from microSD to internal UFS while
booted from microSD:

```sh
mkfs.ext4 -L rmx3081-ufs /dev/disk/by-partlabel/userdata
mkdir -p /mnt/ufs
mount /dev/disk/by-partlabel/userdata /mnt/ufs
rsync -aAXH --exclude={"/dev/*","/proc/*","/sys/*","/tmp/*","/run/*","/mnt/*","/media/*","/lost+found"} / /mnt/ufs/
sync && umount /mnt/ufs
reboot
```

---

## Returning to Stock Android

Reboot to fastboot (`Volume Down + Power`) and flash your backed-up stock boot image:

```sh
fastboot flash boot stock-boot.img
fastboot reboot
```

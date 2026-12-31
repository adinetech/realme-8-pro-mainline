# Source Provenance & Build Reproducibility

This document records the exact upstream kernel base, patch application
contract, builder environment, and firmware provenance for the **Realme 8 Pro
(`RMX3081` / `SM7125`)** mainline Linux `7.4` port.

## 1. Upstream Linux Kernel Base

| Field | Value |
| :--- | :--- |
| Repository | `https://github.com/sm7125-mainline/linux.git` |
| Branch | `sm7125-7.4.0-next-20261113` |
| Pinned commit | `b609c8409` |
| Reported `kernelrelease` | `7.4.0-rc7-next-20261217-sm7125` |
| Base config | `defconfig` + `arch/arm64/configs/sm7125.config` + [`mainline/configs/rmx3081.fragment`](../mainline/configs/rmx3081.fragment) |

## 2. Patch Series Contract (`mainline/patches/`)

Active patches (`0002`–`0005`, `0007`–`0019`) are applied in lexical order by
[`mainline/build_boot.sh`](../mainline/build_boot.sh) against the pinned base
commit above.

- **Format:** All active patches carry standard `From:`, `Subject:`,
  `Signed-off-by:`, and `diff --git` headers so they can be inspected and
  rebased cleanly with standard Git tooling (`git am` or `patch -p1`).
- **Retired patches:**
  - Former `0001` (`qcom_qg` `SCOPE=Device` workaround) — replaced by
    in-kernel `qcom_qg` (`0010`–`0011`) + `qcom_smb5_charger` (`0012`–`0014`).
  - Former `0006` (`hci_qca` IBS power-off reset by Birk Skyum) — merged
    upstream in Linux `7.4`.
- See [`mainline/patches/README.md`](../mainline/patches/README.md) and
  [`UPSTREAMING.md`](../UPSTREAMING.md) for per-patch upstream status.

## 3. Build Environment & Tooling

- **Container:** [`mainline/Dockerfile`](../mainline/Dockerfile) (`--platform linux/arm64`, native aarch64 Ubuntu userspace and toolchain).
- **Boot image packing:** [`build/mkbootimg.py`](../build/mkbootimg.py) (Android Boot Image v2, 15-slot DTB with `DTC_FLAGS="-@"`).
- **AVB signing:** [`build/avbtool.py`](../build/avbtool.py) (AOSP MIT-licensed tool), `SHA256_RSA2048` hash footer for the `64 MiB` (`67108864` B) `boot` partition using a locally generated, uncommitted key (`build/generate_testkey.sh`).
- **Rootfs builder:** [`mainline/build_rootfs_ubuntu.sh`](../mainline/build_rootfs_ubuntu.sh) (Ubuntu `24.04` `noble` arm64 via `debootstrap`).

## 4. Firmware Provenance (Zero Redistribution)

No proprietary firmware binaries are stored in this repository.

- **Redistributable `linux-firmware` files** (copied from `/opt/fw` in the builder container during `build_boot.sh`): standard Wi-Fi/BT/GPU files from Ubuntu/upstream `linux-firmware`.
- **Device-specific files** (copied from **your own phone** via [`tools/extract-firmware.sh`](../tools/extract-firmware.sh) or bind-linked read-only at boot from `/dev/disk/by-partlabel/modem` and `/dev/disk/by-partlabel/bluetooth`):
  - GPU ZAP: `a615_zap.{mdt,b00,b01,b02,mbn}`
  - GPU microcode: `a618_gmu.bin`, `a630_gmu.bin`, `a630_sqe.fw`
  - Wi-Fi board data: `bdwlan.bin` → `ath10k/WCN3990/hw1.0/board.bin`
  - Bluetooth firmware/NVM: `crbtfw*`, `crnv*`
  - Modem / ADSP / Venus: `modem.*`, `adsp.*`, `venus.*`, `*.jsn`
  - Speaker tuning: `aw88261_acf.bin`

## 5. Golden Image SHA-256 Checkpoints

Local image artifacts in `out/` and `backups/` are Git-ignored and verified by
SHA-256 before flashing:

| Milestone | Image | SHA-256 |
| :--- | :--- | :--- |
| Linux `7.4` (current) | `out/mainline-7.4.0-rmx3081.img` | `7af52d951d8571510fcd14737887bb42cfe394ec5b11c4ef08535769b3ee658d` |
| Linux `6.14.7` Layer 14j (rollback baseline) | `out/mainline-6.14.7-layer14j-qg-fix.img` | `94f79a9ae9ee61c5b5be630e87769c152bea9b13913f4beeda7eb742c2c08f2f` |

Pre-built release assets are published with `SHA256SUMS.txt` on
[GitHub Releases](https://github.com/adinetech/realme-8-pro-mainline/releases).

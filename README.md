# Realme 8 Pro (`RMX3081` / `SM7125`) — Mainline Linux `6.14.7`

[![Repo Checks](https://github.com/adinetech/realme-8-pro-mainline/actions/workflows/ci.yml/badge.svg)](https://github.com/adinetech/realme-8-pro-mainline/actions/workflows/ci.yml)
[![License: GPL-2.0-only](https://img.shields.io/badge/License-GPL--2.0--only-blue.svg)](LICENSE)

Mainline Linux bring-up, kernel patches, device tree, and tooling for the
**Realme 8 Pro** (`RMX3081`, Qualcomm Snapdragon 720G / `SM7125`), running
native **Ubuntu Server `24.04.5 LTS`** (`systemd` PID 1) on internal UFS with
microSD fallback.

- **Kernel base:** `sm7125-mainline/linux` (`linux-6.14.7`, commit `d7ab6144b`)
- **Current golden image:** `mainline-6.14.7-layer13c-usb5w.img` (`SHA-256: 8690df86...201`)
- **Docs:** [Hardware & QHEE Notes](MAINLINE.md) · [Upstreaming Guide](UPSTREAMING.md) · [Contributing](CONTRIBUTING.md) · [License](LICENSE)

---

## Hardware Status

| Subsystem | Status | Summary |
| :--- | :---: | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot, internal UFS `/dev/sda10` (`~200 MiB/s`), microSD fallback |
| OLED display & touch | Working | Samsung `AMS643XY01` (`1080x2400`), DPU, backlight, `ft5426` touch, Layer 12e power-button wake fix |
| GPU (Adreno 618) | Working | Freedreno (`GLES 3.2`); `a615_zap.mbn` authenticates (`a0=0`) with SHM Bridge disabled |
| Wi-Fi (`WCN3990`) | Working | `ath10k_snoc`, auto-connect via `NetworkManager` (`2.4` / `5 GHz`), `wifi.powersave = 2` |
| Bluetooth (`WCN399x`) | Working | `hci0` + `bluetoothd`, BLE GATT & BR/EDR PAN, `hci_qca` IBS reset fix (`0006`) |
| USB / Type-C | Working | Dual-role Type-C (`5 V / 3 A` sink, `5 V / 1 A` `5 W` source cap), OTG host, RNDIS `usb0` hotplug udev rule |
| Audio (`ADSP` / `WCD9375`) | Working | `remoteproc1` running, SoundWire `card0` (`Realme-8-Pro`), PipeWire |
| Bottom speaker (`AW88261`) | Working | `i2c0@0x35` over `TERTIARY_MI2S_RX`, PID `0x1852` patch (`0008`) |
| Ultrawide camera (`HI846`) | Working | PM8008 + CCI0 + CAMSS + CSIPHY1; 4-lane `3264x2448` (8MP) & `1632x1224` packed 10-bit RAW |
| Battery / charging | Working | `pm6150_chgr_minimal` (`3.0 A` ICL/FCC, `fv_mv=4400`, JEITA) + `rmx3081_battery_status` `v3.3` (56-pt LUT, dynamic capacity learning, `10A` QG fix `0010`) + `rmx3081-batt-guard` |
| Containers (Docker) | Working | Docker `29.1.3` with `cgroup2`, `overlay2`, full `docker0` bridge + NAT modules |
| Haptics / Flash / RGB LED | Working | `pm6150_vib`, `pm6150l_flash`, PM6150L `rgb:status` (LPG 1/2/3) |
| Thermals / RTC | Working | `qcom-tsens`, PMIC zones, battery thermistor ADC, `/dev/rtc0` |
| USB Wi-Fi / Ethernet | Configured | Built-in `MT7601U` (`148f:7601`) & `AX88179/AX88178A` with hotplug watcher (adapter test pending) |
| Cellular / Modem / GPS | Partial | `remoteproc0` + `rmtfs` running with 40+ QMI services live; `ModemManager` pending |
| Other cameras / IIO sensors | Not started | Main/macro/depth/front cameras and accel/gyro/prox/ALS not yet wired |

See **[MAINLINE.md](MAINLINE.md)** for full register-level checkpoints, SHA-256
rollback baselines (`Layer 3`–`Layer 13c`), camera pipeline details, and debug notes.

---

## Key Highlights

- **QHEE / SHM Bridge fix (`mainline/patches/0007`):** Realme's ABL applies `dtbo[17]`
  and overwrites `/compatible` to `qcom,atoll-ab*`, bypassing `qcom_tzmem_blacklist[]`
  and breaking `rmtfs_mem`, `a615_zap`, and `adsp`. Blacklisting `qcom,atoll-ab`
  and `qcom,atoll-ab-idp` unlocks GPU ZAP, Wi-Fi, ADSP audio, and modem simultaneously.
- **Factory-profile fuel gauge (`v3.3`), `10A` QG ADC fix (`0010`) & battery guard:** Reads
  PM6150 `PERPH_SUBTYPE (0x4805 = 0x04, QG_ADC_IBAT_10A)` for true `305.176 µA/LSB`
  current scaling, uses the `RMX3081` (`206B1`) 56-point OCV LUT with true
  `R_int = 95 mΩ`, dynamically auto-learns aged cell capacity on `≤ 20% → 100%`
  cycles (`4.40 V` float / `<100 mA` Full, `3.20 V` `0%`), blocks upward OCV
  climbs while discharging, and pairs with `tools/rmx3081-batt-guard` (`3.30 V`
  warn / `3.20 V` clean shutdown / `3.00 V` hard cutoff).
- **USB-C `5 W` source cap (`Layer 13c`):** Caps Type-C source output to `5 V / 1.0 A`
  (`source-pdos = 0x26019064`, `OTG_CURRENT_LIMIT_CFG = 0x01`) to avoid boost brownouts
  on aged cells, paired with `tools/99-rmx3081-usb0.rules` for instant RNDIS SSH recovery.
- **Camera & audio fixes:** `hi846` lane-table + runtime-PM bugfixes + 8MP `288 MHz`
  mode (`0003`–`0005`), `pm8008` regulator-only probe (`0002`), and `aw88261` PID `0x1852`
  smart-PA support (`0008`).

---

## Quick Start

### 1. Build kernel, DTB & initramfs

Prerequisites: Docker/OrbStack and OpenSSL.

```sh
./build/generate_testkey.sh   # local dev-only AVB key (gitignored)

docker run --rm -v "$PWD:/work" -v rmx3081_mainline_src:/src -w /work \
  rmx3081-mainline-builder bash /work/mainline/build_layer2.sh
```

### 2. Sign a boot image (AVB)

```sh
python3 build/avbtool.py add_hash_footer \
  --image out/mainline-layer3-boot.img \
  --partition_name boot \
  --partition_size 67108864 \
  --key build/testkey_rsa2048.pem \
  --algorithm SHA256_RSA2048
```

### 3. Verify repository checks

```sh
./tools/check-repo.sh
```

Runs `bash -n`, `shellcheck -S warning`, Python syntax checks (including
extensionless helpers), patch header audit, and secret hygiene scanning. The
same check runs on GitHub Actions for every push and PR.

---

## Repository Layout

| Path | Purpose |
| :--- | :--- |
| `mainline/dts/` | Canonical board DTS (`sm7125-realme-rmx3081.dts`) and downstream ABL stubs |
| `mainline/patches/` | Unified kernel patch series (`0001`–`0010`) — see [`mainline/patches/README.md`](mainline/patches/README.md) |
| `mainline/modules/` | Out-of-tree `pm6150_chgr_minimal` (`fv_mv`, JEITA) and `rmx3081_battery_status` (`v3.3`, dynamic learning) |
| `mainline/build_*.sh` | Kernel, DTB, initramfs, and rootfs build scripts |
| `tools/` | Runtime helpers, `99-rmx3081-usb0.rules`, `rmx3081-batt-guard`, `hi846_raw2png.py`, login1 shim, `check-repo.sh` |
| `build/` | Mainline AVB signing tools (`avbtool.py`, `generate_testkey.sh`) |

Large images, firmware blobs, backups, kernel trees, keys, and local handoff
notes are intentionally excluded via `.gitignore`.

---

## Credits & Related Repositories

- [`sm7125-mainline/linux`](https://github.com/sm7125-mainline/linux) — upstream SM7125 mainline base
- [`asidko/pm6150-charger-mainline`](https://github.com/asidko/pm6150-charger-mainline) — vendored `pm6150_chgr_minimal` v0.4 (GPL-2.0)
- **Birk Skyum** — `hci_qca` WCN3990 IBS power-off reset fix (`mainline/patches/0006`)
- [`realme-8-pro-docker-kernel`](https://github.com/adinetech/realme-8-pro-docker-kernel) — companion Android/Docker kernel workspace

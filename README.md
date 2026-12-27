# Realme 8 Pro (`RMX3081` / `SM7125`) — Mainline Linux `6.14.7`

[![Repo Checks](https://github.com/adinetech/realme-8-pro-mainline/actions/workflows/ci.yml/badge.svg)](https://github.com/adinetech/realme-8-pro-mainline/actions/workflows/ci.yml)
[![License: GPL-2.0-only](https://img.shields.io/badge/License-GPL--2.0--only-blue.svg)](LICENSE)

Mainline Linux bring-up, kernel patches, device tree, and tooling for the
**Realme 8 Pro** (`RMX3081`, Qualcomm Snapdragon 720G / `SM7125`), running
native **Ubuntu Server `24.04.5 LTS`** (`systemd` PID 1) on internal UFS with
microSD fallback.

- **Kernel base:** `sm7125-mainline/linux` (`linux-6.14.7`, commit `d7ab6144b`)
- **Current golden image:** `mainline-6.14.7-layer14d-venus.img` (`SHA-256: f34b7d81...f6a`)
- **Docs:** [Hardware & QHEE Notes](MAINLINE.md) · [Upstreaming Guide](UPSTREAMING.md) · [Contributing](CONTRIBUTING.md) · [License](LICENSE)

---

## Hardware Status

| Subsystem | Status | Summary |
| :--- | :---: | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot, internal UFS `/dev/sda10` (`~200 MiB/s`), microSD fallback |
| OLED display & touch | Working | Samsung `AMS643XY01` (`1080x2400`), DPU, backlight, `ft5426` touch, Layer 12e power-button wake fix |
| GPU (Adreno 618) | Working | Freedreno (`GLES 3.2`); `a615_zap.mbn` authenticates (`a0=0`) with SHM Bridge disabled |
| Wi-Fi (`WCN3990`) | Working | `ath10k_snoc`, auto-connect via `NetworkManager` (`2.4` / `5 GHz`), `wifi.powersave = 2`, PMF/ADDBA stall fix (`0015`) |
| Bluetooth (`WCN399x`) | Working | `hci0` + `bluetoothd`, BLE GATT & BR/EDR PAN, `hci_qca` IBS reset fix (`0006`) |
| USB / Type-C | Working | Dual-role Type-C (`5 V / 3 A` sink, `5 V / 1 A` `5 W` source cap), OTG host, RNDIS `usb0` hotplug udev rule |
| Audio (`ADSP` / `WCD9375`) | Working | `remoteproc1` running, SoundWire `card0` (`Realme-8-Pro`), PipeWire |
| Bottom speaker (`AW88261`) | Working | `i2c0@0x35` over `TERTIARY_MI2S_RX`, PID `0x1852` patch (`0008`) |
| Ultrawide camera (`HI846`) | Working | PM8008 + CCI0 + CAMSS + CSIPHY1; 4-lane `3264x2448` (8MP) & `1632x1224` packed 10-bit RAW |
| Battery / charging | Working | In-kernel `qcom_qg` (`0010`–`0011`: 10A ADC subtype, DT `battery.yaml` 56-pt×5-temp OCV LUT, `R_int = 95 mΩ`, SDAM persistence, QG IRQs) + `qcom_smb5_charger` (`0012`–`0014`: IRQs, JEITA, `charge_behaviour` & `charge_control_*` AC passthrough) + `rmx3081-batt-guard` |
| Video codec (`qcom-venus`) | Working | Hardware V4L2 M2M decoder (`/dev/video12`: 1080p `H.264` ~79 FPS, `HEVC` ~81 FPS) & encoder (`/dev/video13`: 1080p `H.264` ~76 FPS, `HEVC` ~82 FPS via GStreamer `v4l2h264enc`/`v4l2h265enc`), runtime PM `suspended` when idle |
| Power management (`cpuidle` / `s2idle`) | Working | PSCI OSI `cpuidle` (`WFI`, `cpu-sleep-0-0/1`), cluster `S0`/`S1` (CX retention) & `S2` (AOSS), `QCOM_ICC_BWMON`, `0` `sync_state()` blockers, `s2idle` suspend/resume verified |
| Containers (Docker) | Working | Docker `29.1.3` with `cgroup2`, `overlay2`, full `docker0` bridge + NAT modules |
| Haptics / Flash / RGB LED | Working | `pm6150_vib`, `pm6150l_flash`, PM6150L `rgb:status` (LPG 1/2/3) |
| Thermals / RTC | Working | `qcom-tsens`, PMIC zones, battery thermistor ADC, `/dev/rtc0` |
| USB Wi-Fi / Ethernet | Configured | Built-in `MT7601U` (`148f:7601`) & `AX88179/AX88178A` with hotplug watcher (adapter test pending) |
| Cellular / Modem / GPS | Partial | `remoteproc0` + `rmtfs` + `qrtr` live; QMI `online` RF & multi-RAT **LTE + GSM** tower/network scan verified (no SIM); `rmnet_ipa0` data / `ModemManager` pending |
| Other cameras / IIO sensors | Not started | Main/macro/depth/front cameras and accel/gyro/prox/ALS not yet wired |

See **[MAINLINE.md](MAINLINE.md)** for full register-level checkpoints, SHA-256
rollback baselines (`Layer 3`–`Layer 13c`), camera pipeline details, and debug notes.

---

## Key Highlights

- **QHEE / SHM Bridge fix (`mainline/patches/0007`):** Realme's ABL applies `dtbo[17]`
  and overwrites `/compatible` to `qcom,atoll-ab*`, bypassing `qcom_tzmem_blacklist[]`
  and breaking `rmtfs_mem`, `a615_zap`, and `adsp`. Blacklisting `qcom,atoll-ab`
  and `qcom,atoll-ab-idp` unlocks GPU ZAP, Wi-Fi, ADSP audio, and modem simultaneously.
- **Upstream-style in-kernel battery & SMB5 charger stack (`0010`–`0014`):**
  Moves RMX3081's exact 56-point × 5-temperature (`0/10/25/40/50 °C`) OCV curve
  and live-measured `R_int = 95 mΩ` into standard DT `simple-battery` properties
  (`sm7125-realme-rmx3081.dts`). Upgrades in-kernel `qcom_qg` (`0010`–`0011`) with
  `PERPH_SUBTYPE` `10A` ADC scaling, standard current sign, monotonic coulomb
  counting, PMIC SDAM persistence, dynamic capacity learning, and QG voltage IRQs,
  paired with a clean DT-bound in-kernel `qcom_smb5_charger` (`0012`–`0014`)
  exposing `charge_behaviour` and `charge_control_{start,end}_threshold` (true AC
  passthrough via `CHARGING_ENABLE_CMD=0`), eliminating both out-of-tree modules
  and the `SCOPE=Device` workaround.
- **USB-C `5 W` source cap (`Layer 13c`):** Caps Type-C source output to `5 V / 1.0 A`
  (`source-pdos = 0x26019064`, `OTG_CURRENT_LIMIT_CFG = 0x01`) to avoid boost brownouts
  on aged cells, paired with `tools/99-rmx3081-usb0.rules` for instant RNDIS SSH recovery.
- **Camera & audio fixes:** `hi846` lane-table + runtime-PM bugfixes + 8MP `288 MHz`
  mode (`0003`–`0005`), `pm8008` regulator-only probe (`0002`), and `aw88261` PID `0x1852`
  smart-PA support (`0008`).
- **Power management, Wi-Fi PMF & hardware video (`Layer 14b`–`14d`):**
  Fixes WCN3990 PMF/ADDBA stalls in `ath10k` (`0015`), enables PSCI OSI `cpuidle`
  and `QCOM_ICC_BWMON` with `0` `sync_state()` blockers (dropping `clk_ignore_unused`,
  `pd_ignore_unused`, and `cpuidle.off=1`) plus verified `s2idle` suspend/resume,
  and enables `qcom-venus` hardware decode/encode (`/dev/video12`–`13`) via post-mount
  kernel modules with clean runtime PM suspension.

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
| `mainline/patches/` | Unified kernel patch series (`0002`–`0015`) — see [`mainline/patches/README.md`](mainline/patches/README.md) |
| `mainline/modules/` | Legacy Layer 13c out-of-tree battery/charger modules (superseded by in-kernel `0010`–`0014`) |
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

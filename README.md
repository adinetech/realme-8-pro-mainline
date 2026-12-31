# Realme 8 Pro (`RMX3081` / `SM7125`) — Mainline Linux `7.4`

[![Repo Checks](https://github.com/adinetech/realme-8-pro-mainline/actions/workflows/ci.yml/badge.svg)](https://github.com/adinetech/realme-8-pro-mainline/actions/workflows/ci.yml)
[![License: GPL-2.0-only](https://img.shields.io/badge/License-GPL--2.0--only-blue.svg)](LICENSE)

Mainline Linux bring-up, kernel patches, device tree, systemd services, and
reproducible build tooling for the **Realme 8 Pro** (`RMX3081`, Qualcomm
Snapdragon 720G / `SM7125`), running native **Ubuntu Server `24.04 LTS`**
(`systemd` PID 1) on internal UFS with microSD fallback.

- **Kernel base:** `sm7125-mainline/linux` (`sm7125-7.4.0-next-20261113`, commit `b609c8409`, `7.4.0-rc7-next-20261217-sm7125`)
- **Latest release:** [GitHub Releases](https://github.com/adinetech/realme-8-pro-mainline/releases) (`v0.3.0-linux-7.4`)
- **Docs:** [Install Guide](INSTALL.md) · [Hardware Status](docs/status.md) · [Historical Log](docs/history.md) · [Provenance](docs/PROVENANCE.md) · [Upstreaming Guide](UPSTREAMING.md) · [Security](SECURITY.md) · [Notice](NOTICE.md) · [Contributing](CONTRIBUTING.md)

---

## Hardware Status

| Subsystem | Status | Summary |
| :--- | :---: | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot, internal UFS `userdata` (`~200 MiB/s`), microSD fallback |
| OLED display & touch | Working | Samsung `AMS643XY01` (`1080x2400`), DPU, backlight, `ft5426` touch, Layer 12e power-button wake fix |
| GPU (Adreno 618) | Working | Freedreno (`GLES 3.2`); `a615_zap.mbn` authenticates (`a0=0`) with SHM Bridge disabled |
| Wi-Fi (`WCN3990`) | Working | `ath10k_snoc`, auto-connect via `NetworkManager` (`2.4` / `5 GHz`), `wifi.powersave = 2`, PMF/ADDBA stall fix (`0015`) |
| Bluetooth (`WCN399x`) | Working | `hci0` + `bluetoothd`, BLE GATT & BR/EDR PAN (`hci_qca` IBS reset upstream in `7.4`, built-in `POWER_SEQUENCING_QCOM_WCN`) |
| USB / Type-C | Working | Dual-role Type-C: native **`9 V / 3 A` (`27 W`) fixed USB-PD**, **`40–48 W` USB-PD PPS** (`3.3–21 V / 5 A` APDO), **Realme SuperVOOC / SuperDart** (`RT5125` + `SC8541`, up to `39.3 W` / `8.67 A` IBAT verified), **`5 V / 3 A` (`15 W`) reverse powerbank mode** with live `otg_current_limit` (`0017`) + `rmx3081-rev-guard`/`ctl`, OTG host, RNDIS `usb0` hotplug udev rule |
| Audio (`ADSP` / `WCD9375`) | Working | `remoteproc1` running, SoundWire `card0` (`Realme-8-Pro`), PipeWire |
| Bottom speaker (`AW88261`) | Working | `i2c0@0x35` over `TERTIARY_MI2S_RX`, PID `0x1852` patch (`0008`) |
| Ultrawide camera (`HI846`) | Working | PM8008 + CCI0 + CAMSS + CSIPHY1; 4-lane `3264x2448` (8MP) & `1632x1224` packed 10-bit RAW |
| Battery / charging | Working | In-kernel `qcom_qg` (`0010`–`0011`: 10A ADC subtype, DT `battery.yaml` 56-pt×5-temp OCV LUT, `R_int = 95 mΩ`, load-scaled SDAM persistence, debounced empty cutoff, external-CP `Charging` status, QG IRQs) + `qcom_smb5_charger` (`0012`–`0014`) + **in-kernel Southchip `SC8541` (`5-0065`, `0016`/`0019`) `power_supply` charge-pump driver (`sc8541-charger`)** powering `40–48 W` USB-PD PPS (`40.9 W` USB-C / `38.6 W` `8.64 A` IBAT verified, `rmx3081-pps-chg`/`ctl`), **native Realme SuperVOOC / SuperDart (`RT5125` + `SC8541`, `39.3 W` / `8.67 A` IBAT peak verified, `rmx3081-vooc-chg`/`ctl`)**, and `rmx3081-batt-guard` |
| Video codec (`qcom-venus`) | Working | Hardware V4L2 M2M decoder (`/dev/video12`: 1080p `H.264` ~79 FPS, `HEVC` ~81 FPS) & encoder (`/dev/video13`: 1080p `H.264` ~76 FPS, `HEVC` ~82 FPS via GStreamer `v4l2h264enc`/`v4l2h265enc`), runtime PM `suspended` when idle |
| Power management (`cpuidle` / `s2idle`) | Working | PSCI OSI `cpuidle` (`WFI`, `cpu-sleep-0-0/1`), cluster `S0`/`S1` (CX retention) & `S2` (AOSS), `QCOM_ICC_BWMON`, `0` `sync_state()` blockers, `s2idle` suspend/resume verified |
| Containers (Docker) | Working | Docker `29.1.3` with `cgroup2`, `overlay2`, full `docker0` bridge + NAT modules |
| Haptics / Flash / RGB LED | Working | `pm6150_vib`, `pm6150l_flash` (double-press power button torch), PM6150L `rgb:status` (LPG 1/2/3) |
| Thermals / RTC | Working | `qcom-tsens`, PMIC zones, battery thermistor ADC, `/dev/rtc0` + SNTP sync |
| USB Wi-Fi / Ethernet | Configured | Built-in `MT7601U` (`148f:7601`) & `AX88179/AX88178A` |
| Cellular / Modem / GPS | Partial | `remoteproc0` + `rmtfs` + `qrtr` live; QMI `online` RF & multi-RAT **LTE + GSM** tower/network scan verified (no SIM); `rmnet_ipa0` data / `ModemManager` pending |
| Other cameras / IIO sensors | Not started | Main/macro/depth/front cameras and accel/gyro/prox/ALS not yet wired |

See **[docs/status.md](docs/status.md)** for full subsystem status and known
limitations, **[docs/history.md](docs/history.md)** for register-level
checkpoints and SHA-256 rollback baselines, and
**[docs/PROVENANCE.md](docs/PROVENANCE.md)** for build reproducibility.

---

## Quick Start

For full step-by-step instructions (including backing up stock `boot`, microSD
vs UFS setup, and returning to Android), see **[INSTALL.md](INSTALL.md)**.

### 1. Install userspace daemons & systemd services (on the phone)

```sh
sudo ./tools/install.sh                        # core daemons, udev, NetworkManager, logind
sudo ./tools/install.sh --with-oled --with-docker
```

### 2. Build kernel, modules, initramfs & AVB-signed `boot.img` (from source)

```sh
docker build --platform linux/arm64 -t rmx3081-mainline-builder mainline/
./tools/extract-firmware.sh --adb              # pull GPU/Wi-Fi blobs from your phone

docker run --rm --platform linux/arm64 \
  -v "$PWD:/work" -v rmx3081_mainline_src:/src -w /work \
  rmx3081-mainline-builder bash /work/mainline/build_boot.sh
```

Produces `out/rmx3081-mainline-boot.img` (packed with `build/mkbootimg.py` and
AVB-signed) plus `out/modules-7.4.0-rc7-next-20261217-sm7125.tar.gz`.

### 3. Build a clean Ubuntu `24.04` arm64 rootfs (with all tools pre-installed)

```sh
docker run --rm --privileged --platform linux/arm64 \
  -v "$PWD:/work" ubuntu:24.04 bash /work/mainline/build_rootfs_ubuntu.sh
```

### 4. Verify repository checks

```sh
./tools/check-repo.sh
```

---

## Key Highlights

- **QHEE / SHM Bridge & UBWC ABL fix (`0007`, `0018`):** Realme's ABL applies `dtbo[17]`
  and overwrites `/compatible` to `qcom,atoll-ab*`, bypassing `qcom_tzmem_blacklist[]`
  and `7.4`'s `ubwc_config.c` / `qcom_pd_mapper.c` / `cpufreq-dt-platdev.c` machine matches.
  Matching `qcom,atoll-ab` and `qcom,atoll-ab-idp` unlocks display (`msm-mdss`), GPU ZAP, Wi-Fi, ADSP audio, and modem simultaneously.
- **Upstream-style in-kernel battery & SMB5 charger stack (`0010`–`0014`):**
  Standard DT `simple-battery` 56-pt × 5-temp OCV curve + `R_int = 95 mΩ`,
  in-kernel `qcom_qg` with `10A` ADC subtype (ready for `linux-pm`),
  monotonic coulomb counting, PMIC SDAM persistence, and DT-bound
  `qcom_smb5_charger` with true AC passthrough (`charge_control_*`).
- **Upstream Linux submissions (live on `lore.kernel.org`):**
  - `linux-sound` (`[PATCH v2]`): ASoC core `dai->driver->ops` NULL-pointer fix in `sound/soc/soc-dai.c` ([lore](https://lore.kernel.org/linux-sound/20261227124353.69535-1-hello@adinetech.com/))
  - `linux-media` (`[PATCH 0/2]`): `hi846` PM runtime return & 4-lane mode validation fixes ([lore](https://lore.kernel.org/linux-media/20261227121031.66191-1-hello@adinetech.com/))
- **Native `40–48 W` USB-PD PPS & Realme SuperVOOC / SuperDart (`SC8541` + `RT5125`):**
  In-kernel Southchip `SC8541` (`5-0065`) `power_supply` driver (`0016`/`0019`,
  `/sys/class/power_supply/sc8541-charger/`) unlocks `9 V / 3 A` fixed PD,
  `40–48 W` USB-PD PPS 2:1 direct charging over any standard 5 A PPS charger
  (`40.9 W` USB-C / `38.6 W` (`8.64 A`) into the battery at `94.6%` efficiency
  while cooling `PM6150` by `-14.2 °C`) via `tools/rmx3081-pps-chg` +
  `rmx3081-pps-ctl`, and native proprietary **Realme / OPPO SuperVOOC /
  SuperDart** charging via the on-board `RT5125` VOOC MCU (`i2c-5 @ 0x0e`) +
  `SC8541` (`tools/rmx3081-vooc-chg` + `rmx3081-vooc-ctl`, verified `0x14`
  65 W brick peaking `39.32 W` / `8.67 A` IBAT with full USB RNDIS / PD
  coexistence).
- **Reverse USB-C `5 V / 3 A` (`15 W`) Powerbank Mode (`Layer 14h`–`14i`):**
  Writable `otg_current_limit` sysfs (`0017`, `500 mA` steps) +
  `tools/rmx3081-rev-guard` / `rmx3081-rev-ctl` with automatic `SC8541`
  `EN_OTG | ACDRV2` OVP FET bypass (verified `10.95 W` / `2.71 A` delivered).
- **Power management, Wi-Fi PMF & hardware video (`Layer 14b`–`14d`):**
  WCN3990 PMF/ADDBA fix (`0015`), PSCI OSI `cpuidle` + `QCOM_ICC_BWMON` with
  `0` `sync_state()` blockers and verified `s2idle`, plus `qcom-venus` 1080p
  hardware decode/encode (`/dev/video12`–`13`).

---

## Repository Layout

| Path | Purpose |
| :--- | :--- |
| `mainline/dts/` | Canonical board DTS (`sm7125-realme-rmx3081.dts`) and ABL stubs |
| `mainline/patches/` | Unified `7.4` kernel patch series (`0002`–`0005`, `0007`–`0019`) — see [`mainline/patches/README.md`](mainline/patches/README.md) |
| `mainline/configs/` | Canonical Layer 14j kernel config fragment (`rmx3081.fragment`) |
| `mainline/build_*.sh` | Reproducible one-command `boot.img` (`build_boot.sh`) and Ubuntu `24.04` rootfs (`build_rootfs_ubuntu.sh`) builders |
| `mainline/modules/` | Legacy Layer 13c out-of-tree battery/charger shims (superseded by `0010`–`0014`) |
| `systemd/` | `systemd` service units for audio, battery guard, 48 W PPS, 15 W reverse USB-C, power button/torch, OLED dashboard, NTP, and module init |
| `configs/` | System configs: udev (`99-rmx3081-usb0.rules`), NetworkManager, logind, Docker drop-in, and default `/etc/rmx3081/*.json` |
| `tools/` | `install.sh` (one-command installer), `extract-firmware.sh`, runtime daemons/CLIs (`rmx3081-*`), `hi846_raw2png.py`, `check-repo.sh` |
| `tools/legacy/` | Legacy Layer 7–9 Alpine/Sway/Phosh chroot helpers |
| `build/` | Boot packing (`mkbootimg.py`) and AVB signing (`avbtool.py`, `generate_testkey.sh`) |

Large images, firmware blobs, backups, kernel trees, keys, and local handoff
notes are intentionally excluded via `.gitignore`.

---

## Credits & Related Repositories

- **Adine Vikash** (`hello@adinetech.com`) — Realme 8 Pro (`RMX3081`) mainline bring-up, board DTS, kernel patches (`0002`–`0005`, `0007`–`0014`, `0016`–`0019`), `SC8541` driver / PPS / SuperVOOC / reverse USB-C tooling, and Ubuntu/systemd packaging
- [`sm7125-mainline/linux`](https://github.com/sm7125-mainline/linux) — upstream SM7125 mainline kernel base
- [`asidko/pm6150-charger-mainline`](https://github.com/asidko/pm6150-charger-mainline) — vendored `pm6150_chgr_minimal` v0.4 (GPL-2.0) and original `joyeuse_battery_shim` concept
- **Birk Skyum** — `hci_qca` WCN3990 IBS power-off reset fix (former `0006`, now merged upstream in Linux `7.4`)
- **Shunsuke Nagashima** — upstream `ath-next` WCN3990 PMF peer-flag fix backported in `mainline/patches/0015`
- **The Android Open Source Project (Google)** — `build/avbtool.py` (AVB signing tool)
- [`realme-8-pro-docker-kernel`](https://github.com/adinetech/realme-8-pro-docker-kernel) — companion Android/Docker kernel workspace

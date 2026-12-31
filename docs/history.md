# Historical Bring-Up Log (`Layer 1` – `Linux 7.4`)

> Archived chronological bring-up checkpoints for **Realme 8 Pro (`RMX3081` / `SM7125`)**.
> For the current Linux `7.4` status, known issues, and untested items, see [status.md](status.md).
> For reproducible source provenance, see [PROVENANCE.md](PROVENANCE.md).

Mainline Linux `7.4.0-rc7-next-20261217-sm7125` (upgraded from `6.14.7`) bring-up on **Realme 8 Pro** (`RMX3081`, Snapdragon 720G / `SM7125`, direct `ABL` AVB boot, native Ubuntu Server `24.04.5 LTS` on internal UFS `/dev/sda10` with microSD fallback; Alpine/Phosh/Sway also supported).

## 1. Hardware Status

| Subsystem | Status | Details |
| :--- | :--- | :--- |
| **Boot / SoC / UFS** | Working | Direct `ABL` AVB boot (`testkey_rsa2048.pem` + 15-slot DTB + `abl_compat_stubs.dtsi`), internal UFS `/dev/sda10` (`106 GiB`, `~200 MiB/s`) |
| **OLED Display (`1080×2400`)** | Working | `panel-samsung-ams643xy01` (`mainline/patches/0009`) + `msm_dpu` + hardware backlight (`ae94000.dsi.0`, `0..2047`) + Layer 12e power-button wake fix |
| **3D GPU (`Adreno 618`)** | Working | Freedreno `FD618` OpenGL 4.6 / GLES 3.2 + `a615_zap.mbn` (`id=13`, `a0=0`), `a630_sqe.fw` + `a630_gmu.bin`, with SHM Bridge disabled (`0007`) and `7.4` UBWC ABL compatible matched (`0018`) |
| **Desktop / Input** | Working | Native Ubuntu `systemd` (`NetworkManager`, `udev`, `logind`, `ssh`), headless OLED dashboard (`rmx3081-oled-dash`), `ft5426` touch (Active Mode `0x86=0x00`, `0xa5=0x00`); Alpine Phosh/Sway also supported |
| **Hardware Keys** | Working | Power (`pm8941_pwrkey` OLED toggle), Vol Up (`pm8941_resin`), Vol Down (`gpio-keys` `gpio117`) |
| **microSD & Rootfs** | Working | `sdhc_2` UHS-I SDR104 (microSD fallback rootfs), internal UFS `/dev/sda10` primary rootfs |
| **Haptics & Flash LED** | Working | `pm6150_vib` (`pm8xxx_vib_ffmemless`), `pm6150l_flash` (`white:flash`, `white:flash_1`) |
| **PM6150L RGB status LED** | Working | `rgb:status` on LPG channels 1/2/3 (`CONFIG_LEDS_QCOM_LPG=y`, `CONFIG_LEDS_CLASS_MULTICOLOR=y`, `CONFIG_QCOM_PBS=y`, `CONFIG_PWM=y`) |
| **Thermals & RTC** | Working | `qcom-tsens` (`thermal_zone0..24`), `pm6150l-thermal`, `pm6150-thermal`, battery `batt_therm` on PM6150L `ADC5_GPIO4_100K_PU` (`0x55`), `/dev/rtc0` |
| **USB (`dwc3` + `pm6150_typec`)** | Working (`48 W` PPS + SuperVOOC + `15 W` reverse OTG) | USB RNDIS SSH (`configs/udev/99-rmx3081-usb0.rules` restores `172.16.42.1/24` on `host -> device` switches), `pm6150_typec` + `pm6150_vbus` (`9 V / 3.0 A` fixed USB-PD via `sc8541-charger` `0016`/`0019`, `40–48 W` USB-PD PPS 2:1 CP via `SC8541` + `rmx3081-pps-chg`, native Realme SuperVOOC / SuperDart via `RT5125` (`i2c-5 @ 0x0e`) + `SC8541` + `rmx3081-vooc-chg`/`ctl`, `5 V / 3.0 A` / `15 W` reverse powerbank with live `otg_current_limit` `0017` + `rmx3081-rev-guard`), OTG Host/HID/Storage |
| **Bluetooth** | Working | `wcn399x`, `hci0` + `bluetoothd` + `CONFIG_BT_BNEP=y` + built-in `CONFIG_POWER_SEQUENCING_QCOM_WCN=y`; stable placeholder BD_ADDR `02:00:00:00:00:01`; `hci_qca` IBS power-off reset is upstream in Linux `7.4` (former `0006` dropped) |
| **Ultrawide camera (`HI846`)** | Working (Layer 8 image) | PM8008 camera power + CCI0 master 1 + CAMSS/CSIPHY1; `hi846` probes `0x0846`; 4-lane `288 MHz` `3264x2448` and `1632x1224` packed 10-bit RAW frames are captured through VFE0 RDI0 |
| **Battery** | Working (in-kernel `qcom_qg` + `qcom_smb5_charger`, `0010`–`0014`) | Standard DT `simple-battery` (`56`-pt × `5`-temp OCV LUT, `R_int = 95 mΩ`, `4.45 V` CC-CV, `6.0 A` FCC, `250 mA` I_term); in-kernel `qcom_qg` (`0010`–`0011`: `10A` ADC subtype, standard current sign, monotonic coulomb counting, hardware `Full` convergence & upward capacity learning, PMIC SDAM persistence, QG IRQs) + `qcom_smb5_charger` (`0012`–`0014`: SMB5 IRQs, ADC ITERM programming, `75/83/90/98 °C` die thermal ladder, JEITA, `charge_behaviour` & `charge_control_*` AC passthrough); `tools/rmx3081-batt-guard` (`3.30/3.20/3.00 V`) |
| **USB Wi-Fi (`MT7601U`)** | Auto-connect configured (Layer 9 image) | `CONFIG_MT7601U=y` supports `148f:7601`; persistent `mt7601u.bin`, `wpa_supplicant`, `iw`, `udhcpc`, and `rmx3081-wifi-up` verified on active/fallback rootfs; `rmx3081-wifi-watch` invokes the helper on boot/hotplug when `wlan0` has no IPv4; adapter association awaits physical USB-host connection |
| **USB Ethernet (`AX88179`)** | Auto-DHCP configured (Layer 9 image) | `CONFIG_USB_NET_AX88179_178A=y`; `ax88179_178a` registered after reboot; `rmx3081-wifi-watch` brings an ASIX `eth0` up with `udhcpc` on boot/hotplug; physical link test pending |
| **Wi-Fi (`WCN3990`)** | Working (auto-connect on boot) | `ath10k_snoc` (`WCN3990 hw1.0`, `WLAN.HL.3.2.2`) brings up `wlan0` (~8.9 s), scans 2.4 GHz + 5 GHz, and auto-connects via `NetworkManager` / `wpa_supplicant` (`wifi.powersave = 2`) once `qcom_tzmem` SHM Bridge is disabled and `tqftpserv` (`/tmp`) + `rmtfs` start before `remoteproc0`. `persist` lacks `wlan_mac.bin`, so `permaddr` randomizes on each boot unless pinned via `NetworkManager` `cloned-mac-address` |
| **Audio (`ADSP` / `WCD9375`)** | Working (Layer 11b SoundWire fixed) | `adsp.mdt` (`pas_id=1`) authenticates (`a0=0`), `remoteproc1` is `running`, `wcd_reset_n` released, `swr1`/`swr2` + `wcd937x` RX/TX SoundWire codecs `Attached`, `card0` (`Realme-8-Pro`, `MultiMedia1–3`) and `Headset Jack` registered |
| **Bottom loudspeaker (`AW88261`)** | Working | `i2c0@0x35` (`GPIO 111` HIGH) over `TERTIARY_MI2S_RX` (`gpio63–66`, `mi2s_2`); `0008` patch accepts `PID 0x1852`, skips `aw88261_reg_force_set()`, and forces soft-reset + reload on start (`aw88261_dai_ops` is now upstream in `7.4`). Verified audible playback with `aw88261_acf.bin` |
| **Video codec (`qcom-venus`)** | Working | Hardware V4L2 M2M decoder (`/dev/video12`) & encoder (`/dev/video13`), runtime PM `suspended` when idle |
| **Power management** | Working | PSCI OSI `cpuidle` (`state0`–`state2`), `QCOM_ICC_BWMON`, `0` `sync_state()` blockers, `s2idle` suspend/resume verified |
| **Cellular / Modem / GPS** | Partial (QMI live) | `rmtfs_mem` (`SMC 0x42000c16`) returns `a0=0`, `rmtfs -P -r -s` serves `/dev/qcom_rmtfs_mem1`, `remoteproc0` `running` with 40+ QMI services on QRTR (`qmicli -d qrtr://0` verified); `ModemManager` data pending |

## 2. Patch Series Overview

Based on `sm7125-mainline/linux` (`sm7125-7.4.0-next-20261113`, commit
`b609c8409`, `7.4.0-rc7-next-20261217-sm7125`). All active kernel patches
(`0002`–`0005`, `0007`–`0019`) live under
[`mainline/patches/`](../mainline/patches/README.md) and are applied idempotently
by [`mainline/build_boot.sh`](../mainline/build_boot.sh). See
[UPSTREAMING.md](../UPSTREAMING.md) for the full patch-by-patch upstream readiness
matrix and DCO requirements.

## 3. `QHEE` (`0x42000c16`), `TZ` (`0xffcfffbb`) & `7.4` UBWC — Root Cause & Resolution

* **Root cause:** Realme's ABL applies `dtbo[17]` at boot and overwrites the root `/compatible` property from `"realme,rmx3081", "qcom,sm7125"` to `"qcom,atoll-ab-idp", "qcom,atoll-ab", "qcom,idp"`. That caused `of_machine_is_compatible("qcom,sm7125")` inside `qcom_tzmem_init()` to return `false`, bypassing `qcom_tzmem_blacklist[]` and calling `qcom_scm_shm_bridge_enable()` globally in QHEE at `0.28 s`. On Linux `7.4`, it also broke `qcom_ubwc_config_get_data()` (`drivers/soc/qcom/ubwc_config.c`), causing `msm-mdss` and GPU probe to fail with `-EINVAL`.
* **Fix (`0007` + `0018`):** Add `"qcom,atoll-ab"` and `"qcom,atoll-ab-idp"` to `qcom_tzmem_blacklist[]` (`0007`) and alongside `"qcom,sm7125"` in `ubwc_config.c`, `qcom_pd_mapper.c`, and `cpufreq-dt-platdev.c` (`0018`).
* **Verified live results on hardware (SHM Bridge disabled):**
  * `qcom_scm firmware:scm: SHM Bridge not supported` at `0.28 s`.
  * `a615_zap.mbn` (`id=13`): `scm_pas_raw: cmd=1 id=13 x0=42000201 a0=0 a1=0 a2=0 ret=0` (previously `0xffcfffbb`).
  * `rmtfs_mem` (`0x42000c16`): `scm_assign_raw: x0=42000c16 ... -> a0=0 a1=0 ret=0`, creating `/dev/qcom_rmtfs_mem1` with zero QHEE hang.
  * `adsp.mdt` (`id=1`): `scm_pas_raw: cmd=1 id=1 x0=42000201 a0=0 a1=0 a2=0 ret=0`, `remoteproc1` `running`, `audio_pd` PDR + `qcom,apr` services (`4:3`, `4:4`, `4:7`, `4:8`) live.
  * `modem.mdt` (`id=4`): `remoteproc0` `running` with `rmtfs -P -r -s` and 40+ QMI services on QRTR (WDS, NAS, Voice, SMS, UIM, GPS, IMS).
  * **Internal WCN3990 Wi-Fi (`ath10k_snoc`):** Creating `/tmp` in initramfs so `tqftpserv` starts cleanly before `remoteproc0` brings up `wlan0` (`WCN3990 hw1.0`, `WLAN.HL.3.2.2`), verified scanning 2.4 GHz and 5 GHz SSIDs.

## 4. Build & Flash

```sh
# Generate a local test-only AVB signing key once (ignored by Git)
./build/generate_testkey.sh

docker build --platform linux/arm64 -t rmx3081-mainline-builder mainline/
docker run --rm --platform linux/arm64 \
  -v "$PWD:/work" -v rmx3081_linux_74:/src -w /work \
  rmx3081-mainline-builder bash /work/mainline/build_boot.sh
```

## 5. Verified Hardware Checkpoints (`Layer 1`–`Linux 7.4`)

> `out/` and `backups/` are Git-ignored local artifacts. The images below document verified milestones; they are not committed. The current Linux `7.4` image is `out/mainline-7.4.0-rmx3081.img` (SHA-256 `7af52d951d8571510fcd14737887bb42cfe394ec5b11c4ef08535769b3ee658d`), while the golden `6.14.7` Layer 14j rollback baseline (`out/mainline-6.14.7-layer14j-qg-fix.img`, SHA-256 `94f79a9ae9ee61c5b5be630e87769c152bea9b13913f4beeda7eb742c2c08f2f`) and earlier baselines remain untouched.

| Step | Local artifact | SHA-256 | Verified result |
| :--- | :--- | :--- | :--- |
| **1 — 5 V dual-role Type-C sink** | `out/mainline-6.14.7-test-typec-sink.img` | `744d563ad13e…` | `power-role = "dual"`, `try-power-role = "sink"`, 5 V sink PDO; USB RNDIS and 5 V VBUS active |
| **2 — PM6150L RGB status LED** | `out/mainline-6.14.7-test-typec-rgbled.img` | `90eb10ec673c…` | `rgb:status` on LPG channels 1/2/3 with `CONFIG_LEDS_QCOM_LPG=y`, `CONFIG_LEDS_CLASS_MULTICOLOR=y`, `CONFIG_QCOM_PBS=y`, `CONFIG_PWM=y` |
| **3 Phase A/B/C — battery therm + charger** | `out/mainline-6.14.7-test-typec-rgbled-temp.img` | `8219ebd8b538…` | `batt_therm` fixed to PM6150L `ADC5_GPIO4_100K_PU` (`0x55`) + `gpio10` `bias-high-impedance` (~34.1 °C); `pm6150_chgr_minimal.ko` v0.4 (`f337305ff92b…`) verified charging at both `500/500 mA` and the driver defaults (`FULLON_CHARGE`) |
| **4 — boot-integrated charger golden image** | `out/mainline-6.14.7-layer4-charger.img` → `backups/mainline-6.14.7-layer4-charger.img` | `e1ccf48b7e71…` | Initramfs builds and auto-loads `pm6150_chgr_minimal.ko`; verified across a real reboot with `FULLON_CHARGE`, negative cell current, `rgb:status`, and the 5 V Type-C sink |
| **5 — UPower status golden image** | `out/mainline-6.14.7-layer5-upower.img` → `backups/mainline-6.14.7-layer5-upower.img` | `7f3b9da59db9…` | `qcom_qg` is `scope=Device`; `rmx3081_battery_status` forwards real telemetry and reports `Charging`; UPower shows `rmx3081_battery` as the single system battery with positive energy rate |
| **6 — Bluetooth golden image** | `out/mainline-6.14.7-layer6-bt.img` → `backups/mainline-6.14.7-layer6-bt.img` | `de52c94d2e1e062f1a4a1d9886582849d6d1913d982ad01d3edbfd7f2919a606` | `&uart3` supplies a stable `local-bd-address`; `hci0` is a configured `public` controller at `02:00:00:00:00:01` on boot, `bluetoothctl` power/scan works without manual `public-addr`, and Layer 5 charging/UPower/`rgb:status`/5 V sink remain working |
| **7 — HI846 ultrawide camera probe golden image** | `out/mainline-6.14.7-layer7-cam-hi846.img` → `backups/mainline-6.14.7-layer7-cam-hi846.img` | `5cd1b94d95160b14b4b5d28b8ebfcbfccdfb5c6d7960045e52f3feb49f472279` | PM8008 regulators + CCI0 master 1 + CAMSS/CSIPHY1 bring up `HI846` with chip ID `0x0846` and zero-based 4-lane `data-lanes = <0 1 2 3>`; the `media-ctl` pipeline is active, while raw CSI-2 frame DMA capture remains the next step |
| **7B — HI846 raw capture golden image** | `out/mainline-6.14.7-layer7b-cam-hi846-capture.img` → `backups/mainline-6.14.7-layer7b-cam-hi846-capture.img` | `76dbc8a75cbde7c618e1f728eabf04845e0b63fa35e474731a863f9a54934877` | Fixes the HI846 stream-on return-value bug; real `1632x1224` packed 10-bit RAW frames are captured after reboot through CSIPHY1/CSID0/VFE0 RDI0, with Layer 6 charging/UPower/Bluetooth/`rgb:status`/5 V sink preserved |
| **8 — HI846 8MP full-resolution image** | `out/mainline-6.14.7-layer8-cam-hi846-8mp.img` → `backups/mainline-6.14.7-layer8-cam-hi846-8mp.img` | `8e18f568852059a66aebf15f76b3a692282116121cf776fdce56fe5fa73d8347` | Adds the 4-lane `3264x2448` mode at `288 MHz` with `frame_len=2526`; full-resolution and 2MP `pGAA` captures are verified after reboot through CSIPHY1/CSID0/VFE0 RDI0, with Layer 6/7B features preserved |
| **9 — MT7601U USB Wi-Fi golden image** | `out/mainline-6.14.7-layer9-wifi-mt7601u.img` → `backups/mainline-6.14.7-layer9-wifi-mt7601u.img` | `9ea0f1cba218a40697e3ac7591b2e46b516fac5e2db4461400d987f2763a783e` | Built-in `mt7601u` and `ax88179_178a`, early/persistent firmware, and active/fallback Wi-Fi userspace verified after reboot; charging/UPower/Bluetooth/RGB/8MP checks pass. Physical adapter association remains pending |
| **10 — SHM Bridge fix & WCN3990 Wi-Fi/ADSP/ZAP/Modem** | `backups/mainline-6.14.7-layer10-shmbridge-wifi.img` | `5af8acf4…` | Disables QHEE SHM Bridge via `0007` (`qcom,atoll-ab` / `qcom,atoll-ab-idp`); unlocks Adreno ZAP, `rmtfs_mem`, `adsp`, `modem` (40+ QMI services), and internal `WCN3990` Wi-Fi (`wlan0`) |
| **11 / 11b — WCD9375 ALSA `card0` & Fuel Gauge v2.0** | `backups/mainline-6.14.7-layer11b-audio-wcd9375-fg.img` | `a13f2242…` | Adds LPASS macros + `q6afedai`/`q6asmdai`, releases `wcd_reset_n` (`wcd_rx` `Attached`), and ships pure coulomb-counter `rmx3081_battery_status` v2.0 |
| **12 / 12c — `AW88261` (`PID 0x1852`) bottom loudspeaker** | `backups/mainline-6.14.7-layer12c-speaker-fixed.img` | `81db0e169a3a2ebfefd789648a31ceca8554f090d3658afa68b886827de774fb` | Enables `gpi_dma0` + `i2c0@0x35` (`GPIO 111` HIGH) + `TERTIARY_MI2S_RX`; patch `0008` accepts `0x1852`, adds empty `aw88261_dai_ops`, skips `aw88261_reg_force_set()` (preserves boost regs `0x62, 0x64–0x68`), and forces soft-reset + reload on start. Audible beep-beep-beep and back-to-back fresh-boot playback verified |
| **13c — 5 W USB source cap, `usb0` udev, FG `v3.1`** | `out/mainline-6.14.7-layer13c-usb5w.img` | `8690df86ca65dffb045a3aa58da5b3bdcb7982bf3f8e423538e4b92cc20dc201` | Caps `pm6150_vbus` (`1000 mA`, `0x1152 = 0x01`) and `source-pdos` (`0x26019064`, `5 W`); preserves `sink-pdos` (`15 W`). Pairs with `tools/99-rmx3081-usb0.rules` and `rmx3081_battery_status` v3.1 (56-pt factory LUT, `R_int = 190 mΩ`, live `CURRENT_NOW`) |
| **14 — In-kernel `qcom_qg` + `qcom_smb5_charger` (upstream-friendly)** | `out/mainline-6.14.7-layer14-inkernel-batt.img` | `6996a945801b427b57182eaf60f725bad0d5facf57af9740a8b7cbbf533b6c63` | Replaces both out-of-tree battery/charger `.ko` modules and `0001` scope hack with DT `simple-battery` (56×5 OCV LUT, `95 mΩ`), upgraded in-kernel `qcom_qg` (`0010`–`0011`, PMIC SDAM reboot persistence verified at `t = 0.97 s`), and DT-bound `qcom_smb5_charger` (`0012`–`0014`, 9 hardware IRQs, true AC passthrough `-2.1 mA` @ `online=1`, `force-discharge` verified) |
| **14j — `6.14.7` Golden Baseline (PMF, cpuidle, Venus, 48 W PPS, 15 W rev OTG)** | `out/mainline-6.14.7-layer14j-qg-fix.img` | `94f79a9ae9ee61c5b5be630e87769c152bea9b13913f4beeda7eb742c2c08f2f` | Adds WCN3990 PMF fix (`0015`), PSCI OSI `cpuidle` + `QCOM_ICC_BWMON` (`0` `sync_state` blockers), `qcom-venus` `/dev/video12`–`13`, `9 V / 3 A` PD + `40–48 W` `SC8541` PPS (`0016`), `5 V / 3 A` reverse powerbank (`0017`), and load-scaled SDAM QG fixes |
| **Linux `7.4` — Full Mainline Upgrade (`sm7125-7.4.0-next-20261113`)** | `out/mainline-7.4.0-rmx3081.img` | `7af52d951d8571510fcd14737887bb42cfe394ec5b11c4ef08535769b3ee658d` | Upgraded to `7.4.0-rc7-next-20261217-sm7125` (`b609c8409`); dropped upstreamed `0006` & `aw88261_dai_ops`, migrated `ams643xy01` to `devm_drm_panel_alloc()`, added `0018` (`ubwc_config.c` / `qcom_pd_mapper.c` / `cpufreq-dt-platdev.c` ABL match), built-in `POWER_SEQUENCING_QCOM_WCN=y`, fast-charge tuning (`4.45 V` FV, `250 mA` ADC ITERM, `75/83/90/98 °C` PM6150 die ladder, `qcom_qg` `Full` convergence), and full in-kernel Southchip `SC8541` `power_supply` driver (`0016`/`0019`, `sc8541-charger`). Flashed over Wi-Fi and verified across OLED/wake/torch, GPU, Wi-Fi (7.1 MB/s), BT `hci0`, audio/AW88261, HI846, Venus (`suspended`), `0` `sync_state` blockers, Docker, and full PD/PPS/SuperVOOC/rev-OTG stack |

### In-kernel battery & SMB5 charger architecture (`0010`–`0014`, upstream-friendly)

To replace the legacy out-of-tree modules (`pm6150_chgr_minimal.ko` +
`rmx3081_battery_status.ko` + the former `0001` `SCOPE=Device` workaround), the
entire battery and charger stack is refactored into standard in-kernel Linux
`power_supply` drivers and Device Tree bindings:

* **Standard DT `simple-battery` (`mainline/dts/sm7125-realme-rmx3081.dts`):**
  Encodes Realme's exact `56`-point × `5`-temperature (`0/10/25/40/50 °C`)
  `pc-temp-v1-lut` in `ocv-capacity-celsius` / `ocv-capacity-table-0..4` along
  with `factory-internal-resistance-micro-ohms = <95000>`,
  `charge-full-design-microamp-hours = <4505000>`,
  `voltage-min-design-microvolt = <3200000>`,
  `voltage-max-design-microvolt = <4450000>`,
  `constant-charge-voltage-max-microvolt = <4450000>`,
  `constant-charge-current-max-microamp = <6000000>`,
  `charge-term-current-microamp = <250000>`, `operating-range-celsius = <0 50>`,
  and `alert-celsius = <10 45>`.
* **Upgraded in-kernel `qcom_qg` (`0010`–`0011`):** Detects PM6150
  `PERPH_SUBTYPE (0x4805 = 0x04, QG_ADC_IBAT_10A)`, aligns `CURRENT_NOW` /
  `CURRENT_AVG` sign to Linux `power_supply` ABI (`+` charging, `−` discharging),
  bilinearly interpolates DT OCV tables with IR compensation, runs monotonic
  coulomb counting with dynamic capacity learning persisted directly in
  battery-backed PMIC SDAM (`nvram@b600`), configures hardware `VBAT_LOW` /
  `VBAT_EMPTY` thresholds + optional QG IRQs, links to `&pm6150_smb5` via DT
  `power-supplies`, and exposes writable `charge_control_{start,end}_threshold`
  and `charge_behaviour` on the single canonical `SCOPE=System` battery PSY.
* **DT-bound in-kernel `qcom_smb5_charger` (`0012`–`0014`, `CONFIG_CHARGER_QCOM_SMB5`):**
  Binds to `pm6150_smb5: charger@1000` (distinct from ABL's `pm6150_charger`
  stub), reads limits from `monitored-battery`, uses hardware SMB5 IRQs
  (`usb-plugin`, `chg-state-change`, `bat-ov`, `usbin-icl-change`, `wdog-bark`),
  optional `ADC5_USB_IN_I` / `ADC5_USB_IN_V_16` channels, software JEITA thermal
  supervision, and implements `charge_control_end_threshold` via
  `CHARGING_ENABLE_CMD = 0` (**true AC passthrough** powering `VPH_PWR` from
  VBUS with `0 mA` cell wear; `force-discharge` remains available via
  `charge_behaviour`).

### Legacy Layer 13c out-of-tree battery/charger stack (historical)

Prior to `0011`–`0014`, the charger driver was an out-of-tree module from [asidko/pm6150-charger-mainline](https://github.com/asidko/pm6150-charger-mainline) (GPL-2.0) kept under `mainline/modules/pm6150_chgr_minimal/` alongside `mainline/modules/rmx3081_battery_status/` (`v3.3`). Those sources remain in-tree only as legacy references for running Layer 13c images; `mainline/build_layer2.sh` now builds the in-kernel stack exclusively.

`mainline/modules/rmx3081_battery_status/` implements a factory-calibrated
coulomb-counter fuel gauge and UPower battery status shim on top of `qcom_qg`'s
raw ADC telemetry:

* **PM6150 `QG_ADC_IBAT_10A` (`0x4805 = 0x04`) fix (`0010`):** Hardware
  `PERPH_SUBTYPE` on RMX3081 is `0x04` (`305.176 µA/LSB`, ±10 A), whereas
  unpatched `qcom_qg.c` hardcoded `152.588 µA/LSB` (`QG_ADC_IBAT_5A`), reporting
  half of true current/mAh. Patch `0010` detects the subtype in `qcom_qg_probe()`
  (on unpatched kernels, pass `qg_current_sign=-2` to `rmx3081_battery_status`).
* **Factory 56-point OCV profile:** Embeds the `RMX3081` (`206B1`)
  `pc-temp-v1-lut` (56 SOC rows × 5 temperature columns: `0, 10, 25, 40, 50 °C`)
  and `fcc1-temp-lut` (`4321–4543 mAh`, `4505 mAh` at `25 °C`) with bilinear
  interpolation. All five temperature columns are strictly monotonic.
* **Stale `VOLTAGE_OCV` guard:** On PM6150 `qgauge@4800`, `VOLTAGE_OCV` can
  return a stale `3702800 uV` entry (matching `pc-temp-v2-lut` at `14.0%, 10 °C`)
  despite live cell registers (`0x4870`, `0x4880`, `0x4890–0x489e`, `0x48c0`)
  reading `4.16–4.36 V`. `v3.3` defaults to `use_pon_ocv=N` and rejects any
  `VOLTAGE_OCV` differing by more than `150 mV` from live IR-compensated
  `(V_now, I_now)`.
* **Live-measured DC `R_int`:** Validated across three independent tests
  (discharge step, 6-point `0/1/2/4/8`-core linear fit `R² = 0.988`, and
  charge-vs-discharge swing); with true `10A` ADC current scaling, true DC
  internal resistance is **`95 mΩ`** (`batt_r_int_mohm = 95`).
* **Dynamic capacity auto-learning & monotonic rest correction:** Tracks full
  charge cycles starting at `≤ 20%` and reaching full taper (`≥ 4.39 V`,
  `<100 mA`) to automatically learn and refine `learned_full_uah` (clamped
  `50–105%` of design, 75/25 EMA) as the battery ages — no hardcoded per-device
  capacity needed. Rest OCV drift correction (`|I| < 250 mA`) is rate-limited
  to once every `10 s` and strictly monotonic (never pulls SOC upward while
  discharging or downward while charging).
* **Float voltage, `0%` cutoff & low-battery guard:** `pm6150_chgr_minimal`
  adds a clamped `fv_mv` override (`3600..4440 mV`, e.g. `fv_mv=4400` →
  `FLOAT_VOLTAGE_CFG 0x1070 = 0x50`) and reads calibrated
  `rmx3081_battery/capacity` for `term_capacity`. `rmx3081_battery_status`
  converges to `100% Full` below `100 mA` at `4.40 V` float and clamps to `0%`
  at `3.20 V` while discharging, paired with `tools/rmx3081-batt-guard`
  (`3.30 V` warning, `3.20 V` clean `poweroff`, `3.00 V` hard emergency cutoff).
* **Module parameters:** `qg_current_sign` (`-1`, or `-2` on unpatched `10A` QG
  kernels), `batt_r_int_mohm` (`95`), `learned_full_uah` (`0` = auto/learned),
  `auto_learn` (`Y`), `full_uah_override` (`0` = auto), `seed_capacity_pct`
  (`-1` = auto), `use_pon_ocv` (`N`), and `tcpm_psy_name`.

The companion `mainline/patches/0001-power-supply-qcom_qg-expose-scope-device.patch` (upstream-credited) marks `qcom_qg` as `scope=Device`. `mainline/build_layer2.sh` applies it idempotently before the kernel build, so UPower treats the synthetic `rmx3081_battery` as the system battery while the raw gauge remains available for diagnostics and the charger module.

### Bluetooth BD_ADDR integration

`qca_check_bdaddr()` marks the WCN3990 default NVM address with `HCI_QUIRK_USE_BDADDR_PROPERTY`; without a `local-bd-address` property the controller stays `HCI_UNCONFIGURED` and BlueZ reports `No default controller available`. The `&uart3` `bluetooth` child supplies a stable placeholder locally administered public BD_ADDR `02:00:00:00:00:01`. The `bluetooth-controller.yaml` binding stores address bytes least-significant first, so the DTS literal is `[01 00 00 00 00 02]`. Layer 6 keeps the existing `qca/crbtfw21.tlv` rampatch and `qca/crnv21.bin` NVM firmware, and `hci0` is immediately available to `bluetoothctl` after boot.

The BT-fix test image adds `mainline/patches/0006-bluetooth-hci-qca-reset-ibs-state-on-power-off.patch`. The WCN3990/QCA power-off path left host-side IBS state and timers alive after the controller lost power, so a later setup could send frames without the required wake indication and fail with `Frame reassembly failed (-84)` and `Opcode 0x0c03 failed: -110`. The patch stops IBS work and timers, flushes queued data, and resets both IBS state machines to asleep in `qca_power_shutdown()`. On the rebuilt image `hci0` powers on, BLE discovery and a GATT connection work, and an Android phone's Bluetooth PAN profile provides DHCP and internet over `bnep0` while RNDIS remains attached.

### Bluetooth tethering

Install Alpine `bluez-tools` for `/usr/bin/bt-network`, pair and trust the NAP in `bluetoothctl`, and put `PAN_PEER=XX:XX:XX:XX:XX:XX` in a device-local `/usr/local/etc/rmx3081-pan.conf`. `/usr/local/bin/rmx3081-pan-up` connects the NAP, waits for `bnep0`, runs bounded DHCP, starts background lease renewal, and replaces the default route with the PAN gateway. `tools/udhcpc-default.script` now uses `ip route replace` so a Bluetooth, Wi-Fi, or Ethernet lease can take over from the RNDIS default route without a manual route delete.

### HI846 camera integration

Layer 7 wires the RMX3081 ultrawide camera through the mainline PM8008 MFD/regulator, Qualcomm CCI and CAMSS drivers. The PM8008 is on `i2c9` at address `0x08`; `pm8008_l4` provides 2.8 V `VANA`, `pm8008_l5` provides 1.8 V `VIO`, and a GPIO70 fixed regulator provides 1.2 V `VDIG`. `mainline/patches/0002-mfd-qcom-pm8008-allow-regulator-only-without-irq.patch` adds a regulator-only fallback because the PM8008 interrupt output is not connected on this board.

The HI846 is on CCI0 master 1 at 7-bit address `0x22` (the stock `slave_addr:0x44` value is 8-bit). It uses CAMSS CSIPHY1, CAM_CC MCLK4 at 24 MHz and reset GPIO32. Both endpoints use the mainline zero-based lane mapping `data-lanes = <0 1 2 3>`; the stock one-based DTS value must not be copied directly. `mainline/patches/0003-media-i2c-hi846-check-selected-mode-lane-table.patch` makes format changes validate the newly selected mode's 2-lane/4-lane register table.

The clean Layer 7 image was built with `build_layer2.sh`, AVB-signed, flashed to `boot`, and verified across a real reboot:

* The PM8008 driver binds at `9-0008` and exposes `pm8008_l1` through `pm8008_l7`. The HI846 reports `chip id 08 46 using 4 mipi lanes` on `13-0022`.
* `media-ctl` exposes `HI846 -> CSIPHY1 -> CSID0 -> VFE0 RDI0 -> /dev/video0`; the links can be enabled and the sensor/CSID/VFE formats configured through V4L2.
* The CSID0 test generator produced a full 2,506,752-byte color-bar frame through `CSID0 -> VFE0 RDI0 -> /dev/video0`, proving the downstream DMA path. The real sensor then failed because `hi846_set_ctrl()` kept `pm_runtime_get_if_in_use()`'s positive success value (`1`) in its return variable; `__v4l2_ctrl_handler_setup()` treated it as an error and aborted stream-on. Function-graph and I2C traces showed the final `0x0a00 = 0x00` standby write and runtime-PM suspend. CSIPHY1's zero IRQ count is expected because mainline masks all CSIPHY interrupts, not the cause of the failure.
* Layer 6 remains functional: `hci0` powers on and starts discovery at `02:00:00:00:00:01`, both charger/status modules auto-load, `rmx3081_battery` reports `Charging` with about `+296 mA`, UPower reports charging, `rgb:status` is present, and the Type-C source is online at 5 V.

The probe-only image is preserved as `backups/mainline-6.14.7-layer7-cam-hi846.img`; the `#64`, Layer 4, Layer 5 and Layer 6 images remain untouched.

Layer 7B adds `mainline/patches/0004-media-i2c-hi846-clear-positive-pm-success.patch`, which clears the positive runtime-PM success value before `hi846_write_reg_16()` performs its transfer. The clean image was built, AVB-signed, flashed and verified across real reboots. The real `HI846 -> CSIPHY1 -> CSID0 -> VFE0 RDI0 -> /dev/video0` pipeline now captures a non-empty `1632x1224` packed 10-bit RAW `/tmp/frame.raw` of 2,506,752 bytes. No lane-map, settle-count, or CSIPHY supply change was needed; the existing zero-based `<0 1 2 3>` mapping and `vdda-phy`/`vdda-pll` rails are used.

Layer 7B also preserves Layer 6: after the capture reboot, `hci0` powers on and starts discovery at `02:00:00:00:00:01`, both charger/status modules auto-load, `rmx3081_battery` settles at `Charging` with about `+289 mA`, UPower reports `state: charging` with about `1.29 W`, `rgb:status` is present, and the Type-C source is online at 5 V. The verified image is preserved as the current golden backup `backups/mainline-6.14.7-layer7b-cam-hi846-capture.img`; the `#64`, Layer 4, Layer 5, Layer 6 and Layer 7 images remain untouched.

### Full-resolution 8MP mode

`mainline/patches/0005-media-i2c-hi846-add-3264x2448-8mp-mode.patch` adds the downstream 4-lane `3264x2448` register sequence, a `288000000` Hz link frequency and a `2526`-line frame length. The mode's crop covers the full `3264x2448` sensor array. The board DTS adds `288000000` to `link-frequencies`, so the driver's link-frequency menu exposes `80000000`, `200000000` and `288000000` Hz; `hi846` reports `link_frequency=2 (288000000)` in 8MP mode.

The Layer 8 image `out/mainline-6.14.7-layer8-cam-hi846-8mp.img` was built from `mainline/images/Image.gz`, `initramfs.cpio.gz` and the 15-slot DTB, AVB-signed with the same test key as earlier layers, and verified after a real reboot. The VFE0 RDI0 node now negotiates `3264x2448` `pGAA`; its native line stride is 4080 bytes, so an 8MP frame is 9,987,840 bytes (the converter also accepts a padded 4096-byte-line 10,027,008-byte variant).

### Persistent HI846 snapshot tooling

The capture path is wrapped by `/usr/local/bin/rmx3081-cam-snap` (mode `0755`), installed with `media-ctl`, `v4l2-ctl`, the aarch64 glibc loader and runtime libraries in `/usr/local/camtools/`. The helper resets and configures the media graph, sets `SGBRG10_1X10` on the sensor, CSIPHY1, CSID0 and VFE0 RDI0 pads, selects `pGAA` on the video node, applies exposure/gain defaults and streams one frame under `timeout -k 3 15`. `--mode 2mp` selects `1632x1224` with exposure `1800` and analogue gain `96`; `--mode 8mp` (the default) selects `3264x2448` with exposure `2200` and analogue gain `128`; digital gain is `512` in both modes. The output defaults to `/tmp/frame.raw`, the script creates the output directory, verifies the exact frame size and cleans up stale capture processes. `RMX3081_MODE`, `RMX3081_EXPOSURE`, `RMX3081_ANALOGUE_GAIN` and `RMX3081_DIGITAL_GAIN` override the defaults.

The SSH control shell starts in the initramfs, so a persistent-rootfs boot hook bind-mounts the persistent `/usr/local` into that namespace before Sway starts. Both the active rootfs and the UFS fallback image carry the tools. After a real reboot, `/usr/local/bin/rmx3081-cam-snap /tmp/frame.raw` succeeds with `/tmp` initially absent and Layer 6/7B UPower, Bluetooth `02:00:00:00:00:01`, `rgb:status` and HI846 probe checks intact.

`tools/hi846_raw2png.py` is the host-side converter. It auto-detects 2MP (`2506752` bytes) and 8MP (`9987840` native or `10027008` padded) frames, unpacks four 10-bit pixels per five bytes, debayers SGBRG, subtracts the optical black level (64 DN by default), compensates radial lens shading, applies gray-world or daylight white balance, a 3x3 sRGB CCM, soft highlight rolloff, sRGB gamma and an unsharp mask. It prints dimensions plus RAW/PNG min, max, mean and non-zero dynamic range:

```sh
python3 tools/hi846_raw2png.py /tmp/rmx3081_hi846.raw /tmp/rmx3081_hi846.png
```

### MT7601U USB Wi-Fi integration

Layer 9 enables `CONFIG_MT7601U=y` alongside the already built-in `CFG80211`/`MAC80211` and firmware loader. The upstream driver's USB ID table includes `148f:7601`. `CONFIG_USB_NET_AX88179_178A=y` also brings in the ASIX `0b95:1790` Ethernet driver. Both `usbcore` registrations were observed after the Layer 9 reboot. The original Layer 8 DTB is unchanged.

The official `linux-firmware` `mediatek/mt7601u.bin` (version 34, 45,412 bytes, SHA-256 `4511b1d840e22aea2bf5fdca419c91c0d94cbfb291b9ac4f8be6d9100d1a7046`) is stored persistently as `/usr/local/firmware/mt7601u.bin`. `/lib/firmware/mt7601u.bin` links to it in both rootfs copies, the boot hook exposes it in the initramfs namespace, and the new boot image carries an early-firmware fallback with matching bytes. Its redistributable Ralink/MediaTek license is included in the runtime overlay.

`tools/build-wifi-runtime.sh` packages the AArch64 Ubuntu `wpa_supplicant` 2.10 and `iw` 6.7 binaries with their required runtime libraries and static BusyBox `udhcpc`. The networking-specific libraries and binaries live in `/usr/local/wifitools`; glibc loader/libc/libm/libcap are shared with the existing `camtools` installation to reduce the fallback footprint. `/usr/local/bin/wpa_supplicant`, `iw`, `udhcpc`, `rmx3081-wifi-up`, and `rmx3081-wifi-watch` are executable in both rootfs copies. `tools/install-wifi-rootfs.sh` performs an idempotent overlay install, verifies the firmware hash, checks free space, and preserves any local `wpa_supplicant.conf` while enforcing mode `0600`.

`rmx3081-wifi-up` (mode `0755`) checks firmware/configuration/interface readiness, unblocks Wi-Fi, starts `wpa_supplicant` with `/usr/local/etc/wpa_supplicant.conf`, and performs a bounded foreground lease request before starting background DHCP renewal. The DHCP helper converts dotted netmasks to CIDR and applies address/default-route/DNS settings. Credentials are not stored in Git: create the configuration locally with mode `0600`. `RMX3081_WLAN`, `RMX3081_WPA_CONF`, and `RMX3081_WIFI_RUNDIR` override the defaults.

The boot hook starts `/usr/local/bin/rmx3081-wifi-watch` (mode `0755`) with `setsid`, redirects its output to `/var/log/rmx3081-wifi-watch.log`, and returns immediately. The watcher polls every 5 seconds, so missing USB hardware never blocks boot. It invokes `rmx3081-wifi-up` in the background whenever `wlan0` appears without IPv4. For an ASIX AX88179/AX88178A `eth0` without IPv4, it brings the link up, performs a bounded `udhcpc` request, and starts background lease renewal. The watcher uses a `/var/run` lock to keep one instance per boot; RNDIS `usb0` SSH is independent.

The fallback ext4 image was expanded from 348 MiB to 372 MiB, staying within the existing UFS cache partition, to fit the Wi-Fi runtime without deleting rootfs content. Its filesystem passed `e2fsck`; the cache was remounted read-only afterward. The active microSD rootfs and fallback both retain the camera tools and boot hook.

The AVB-signed 64 MiB image was streamed to the device, flashed to `/dev/disk/by-partlabel/boot`, and compared byte for byte against the local image before a real reboot. The minimal initramfs has no init supervisor, so `reboot -f` is required after `sync`; plain BusyBox `reboot` only signals PID 1 and does not restart this environment. After reboot:

* `uname` reported build `#89` and the embedded config confirmed `CFG80211`, `MAC80211`, `FW_LOADER`, `MT7601U`, and `USB_NET_AX88179_178A` all built in. `usbcore` registered both USB drivers, and `/lib/firmware/mt7601u.bin` had the expected 45,412-byte firmware.
* `wpa_supplicant -v`, `iw --version`, and `udhcpc --help` succeeded from `/usr/local/bin`; fallback-mounted copies also ran successfully. No credentials were created or changed.
* `rmx3081_battery` reported `Charging`, UPower reported charging at `74%` with about `1.10 W`, `hci0` was powered at public address `02:00:00:00:00:01`, and `rgb:status` was present.
* `rmx3081-cam-snap --mode 8mp /tmp/layer9-frame.raw` captured exactly `9,987,840` bytes of `3264x2448` `pGAA` data.
* No external USB Wi-Fi/Ethernet adapter was physically connected in this peripheral-mode test setup, so `wlan0` association, DHCP, and ASIX link tests are pending hardware insertion on a USB-host connection. The built-in WCN3990/QHEE blocker is unchanged.

The verified image is preserved as `backups/mainline-6.14.7-layer9-wifi-mt7601u.img`. The `#64`, Layer 4, Layer 5, Layer 6, Layer 7, Layer 7B, and Layer 8 golden images remain untouched.

### Charger live checkpoint

Read-only checks on the live `6.14.7-sm7125+` system confirmed:

* **Capped validation:** `icl_ma=500`, `fcc_ma=500`, `reassert_period_ms=1000`, `term_capacity=100`; hardware `USBIN_CURRENT_LIM (0x1370) = 0x0a`, `FAST_CHRG_CUR_CFG (0x1061) = 0x0a`, `BAT_CHG_STATUS_1 (0x1006) = 0x03` (`FULLON_CHARGE`). A 180-second, 13-sample run stayed at 34.0–34.1 °C with stable registers and no OV/UV, USBIN suspend, JEITA derating, or drift re-apply events.
* **Default-limit validation:** `enable_writes=1`, `reassert_period_ms=1000`, `term_capacity=100`, leaving `icl_ma=1800` and `fcc_ma=2000` at their built-in defaults. Hardware followed with `USBIN_CURRENT_LIM = 0x24`, `FAST_CHRG_CUR_CFG = 0x28`, `APSD_RESULT (0x1308) = 0x04` (CDP), `USBIN_ICL_OPTIONS (0x1366) = 0x01`, and `USBIN_INT_RT_STS (0x1310) = 0x10` (USB present, OV/UV clear).
* A 90.6-second, 19-sample default-limit run stayed at **34.4–34.6 °C**, battery voltage rose **3.899163 → 3.917848 V**, and cell current stayed **−734 to −764 mA** (charging). Every monitored SMB5 register was stable and `dmesg` produced no driver output or faults. The `qcom_qg` capacity estimate stepped 36 → 42%; voltage and current are the meaningful instantaneous evidence, not a literal 6% charge in 90 seconds.
* `BAT_CHG_STATUS_1` remained `0x03` (`FULLON_CHARGE`) throughout both runs. The APSD result identifies a CDP source; the cell current reflects source/system-load/charge-loop conditions rather than a driver-reduced ICL/FCC.
* **Layer 4 boot validation:** the AVB-signed 64 MiB image `out/mainline-6.14.7-layer4-charger.img` (SHA-256 `e1ccf48b7e71e9101ca96b2c4d5fce0d1739746d115951ff1532741fa5c7f784`) was flashed to `boot` and verified across a real reboot. `/init` loaded the module at boot with no manual `insmod`; `lsmod` showed `pm6150_chgr_minimal`, `USBIN_CURRENT_LIM = 0x24`, `FAST_CHRG_CUR_CFG = 0x28`, and `BAT_CHG_STATUS_1 = 0x03`. `qcom_qg` reported 36.0 °C and −434 to −467 mA, while `rgb:status` and the 5 V Type-C sink were active. A three-sample stability check kept all monitored registers fixed and produced no charger faults.
* The verified image is preserved as the Layer 4 golden backup `backups/mainline-6.14.7-layer4-charger.img`; the `#64` rollback image remains untouched.
* **Layer 5 UPower validation:** the AVB-signed 64 MiB image `out/mainline-6.14.7-layer5-upower.img` (SHA-256 `7f3b9da59db94dd6d4b643d2141eed6e82710b26d6306d852f300cc2bdb3cc56`) was flashed and rebooted. Both modules auto-loaded; `qcom_qg/scope` read `Device`; `rmx3081_battery` matched the raw gauge capacity/voltage/temp and reported `current_now = +422363 µA` while charging. UPower 1.91 showed `rmx3081_battery` as the system battery with `state: charging`, positive energy rate, and the Type-C line-power device online. Simulated input-loss and discharge transitions updated cleanly, normal charging was restored, and five consecutive status samples showed no flapping or driver faults.
* The verified image is preserved as the previous golden backup `backups/mainline-6.14.7-layer5-upower.img`; the `#64` and Layer 4 images remain untouched.
* **Layer 6 Bluetooth validation:** the AVB-signed 64 MiB image `out/mainline-6.14.7-layer6-bt.img` (SHA-256 `de52c94d2e1e062f1a4a1d9886582849d6d1913d982ad01d3edbfd7f2919a606`) was flashed to `boot` and verified across a real reboot. Before the DTS change, the live Option A proof on the running Layer 5 system used `mgmt.select 0` and `mgmt.public-addr 02:00:00:00:00:02`: `hci0` became a configured `public` controller, `bluetoothctl power on` succeeded, and a brief scan found nearby devices with no new Bluetooth/HCI errors.
* With the DT property, the controller configures automatically at boot with the placeholder locally administered address `02:00:00:00:00:01`; `bluetoothctl list`, `show`, `power on`, and a brief `scan on` all work without manual `public-addr`. The `wcn399x` firmware still loads `qca/crbtfw21.tlv` and `qca/crnv21.bin`; the only related `dmesg` warning remains the pre-existing boot-time `Frame reassembly failed (-84)` during firmware download.
* Layer 5 features were re-checked after the Layer 6 reboot: both modules auto-load, `rmx3081_battery` reports `Charging`, UPower reports the system battery with positive energy rate, `rgb:status` is present, and the Type-C source is online at 5 V.
* The verified image is preserved as the Layer 6 golden backup `backups/mainline-6.14.7-layer6-bt.img`; the `#64`, Layer 4 and Layer 5 images remain untouched.

---

## Layer 12e — OLED Power-Button Wake, Phosh Desktop, PipeWire & Container Modules

* **OLED power-button wake (`mainline/patches/0009-drm-panel-add-samsung-ams643xy01.patch`):** `ams643xy01_prepare()` now releases `reset_gpio` (`0`) after enabling regulators, and `ams643xy01_disable()` / `ams643xy01_unprepare()` return `0` without sending `DISPLAY_OFF` / `ENTER_SLEEP_MODE` or reasserting `reset_gpio`. Power-button screen off/wake works reliably on the DSI video-mode path.
* **Touchscreen (`ft5426`, `i2c-7 @ 0x38`):** Keep the controller in Active Mode by writing `0x86 = 0x00` and `0xa5 = 0x00` via `i2c-tools` on session startup so Monitor Mode sleep does not drop input.
* **Audio cold-boot (`AW88261` + `PipeWire`):** When `adsp` returns `AFE failed to vote (3)` shortly after boot, `62770000.codec`, `62600000.rxmacro`, and `62620000.txmacro` can stay in deferred probe. Retrying `/sys/bus/platform/drivers_probe` for those three devices brings up `card0` (`Realme-8-Pro`). Disabling `wireplumber`'s `monitor.libcamera` avoids probing `hi846` during boot and stalling the audio session.
* **Charge limit:** `pm6150_chgr_minimal` exposes runtime-writable `/sys/module/pm6150_chgr_minimal/parameters/term_capacity` (e.g. `80`, with `term_hysteresis = 3`).
* **Container / networking modules:** Out-of-tree modules built against the running `6.14.7-sm7125+` kernel tree (`vermagic` matched) load cleanly live: `overlay.ko`, `llc.ko`, `stp.ko`, `ipv6.ko`, `bridge.ko`, `veth.ko`, `macvlan.ko`, and `ipvlan.ko` (with `br_netfilter.ko`, `vxlan.ko`, `wireguard.ko`, and `ip6_udp_tunnel.ko` available). Mount `cgroup2` at `/sys/fs/cgroup` for container runtimes.
* **Pending optional work:**
  * `qcom-venus` hardware video codec: `venus.{b00..b04,mdt}` exist on `/mnt/modem/image/`; `sm7125.dtsi` in `6.14.7` still needs a `venus` DT node (ported from `sc7180.dtsi`).
  * Hiding the duplicate `qcom_qg` `"Extra"` entry in GNOME Power Settings (requires a `upowerd` patch or kernel change; `rmx3081_battery_status` reads `qcom_qg`).
  * Wi-Fi hotspot AP mode (`WCN3990` advertises `AP` support; requires `dnsmasq`, `hostapd`, and `iptables`/`nftables` in userspace).
* **Phosh brightness slider (`tools/rmx3081-login1-backlight`):** Minimal `org.freedesktop.login1` D-Bus shim implementing `org.freedesktop.login1.Session.SetBrightness` on `/org/freedesktop/login1/session/auto` so the native Phosh slider controls `/sys/class/backlight/ae94000.dsi.0` directly under bare `seatd` without PAM/`elogind`.

---

## Layer 13 — Native Ubuntu Server `24.04.5 LTS` (`systemd` PID 1) & Full Docker Bridge Stack

* **Boot chain (`switch_root`):** Initramfs retains early-boot hardware setup (`pm6150_chgr_minimal.ko` with `term_capacity=70`, `rmx3081_battery_status.ko`, `snd-soc-aw88261.ko`, `rmtfs_mem.ko`, USB RNDIS `usb0`, read-only `/mnt/modem` & `/mnt/bt` mounts, firmware symlinks, `qrtr-ns`, `tqftpserv`, `pd-mapper`, `rmtfs`, and `remoteproc0`/`remoteproc1`), bind-mounts `/newroot/ubuntu` to `/sysroot`, copies firmware links, moves `/mnt/modem`, `/mnt/bt`, `/proc`, `/sys`, and `/dev`, and hands PID 1 cleanly via `exec switch_root /sysroot /sbin/init`.
* **Systemd health:** `systemctl is-system-running` reaches **`running`** with zero failed units after masking `proc-sys-fs-binfmt_misc.mount` and `systemd-binfmt.service` (kernel has `CONFIG_BINFMT_MISC` disabled).
* **Logind / power button:** `/etc/systemd/logind.conf.d/10-rmx3081.conf` sets `HandlePowerKey=ignore` and `HandlePowerKeyLongPress=poweroff` so short-press toggles OLED blank/wake (`rmx3081-pwrbtn.service`) instead of shutting down the device.
* **Networking:** `systemd-udevd` enables native `NetworkManager` + `wpa_supplicant` (`wifi.powersave=2`, `usb0` unmanaged) and `openssh-server` on port `22`.
* **Audio cold-boot fix:** `rmx3081-audio.service` retries `/sys/bus/platform/drivers_probe` for `627c0000.pinctrl`, `62770000.codec`, `62600000.rxmacro`, and `62620000.txmacro` to resolve deferred `rx-swr-active-state` / `tx-swr-active-state` probe and bring up `card0` (`Realme-8-Pro`).
* **Docker `29.1.3` full bridge + NAT:**
  * Out-of-tree `vermagic`-matched modules loaded by `rmx3081-mods.service`: `overlay`, `llc`, `stp`, `ipv6`, `bridge`, `veth`, `macvlan`, `ipvlan`, `nf_defrag_ipv4`, `nf_defrag_ipv6`, `nf_conntrack`, `nf_nat`, `x_tables`, `ip_tables`, `iptable_filter`, `iptable_nat`, `iptable_mangle`, `xt_addrtype`, `xt_conntrack`, `xt_comment`, `xt_nat`, `xt_MASQUERADE`, and `br_netfilter`.
  * `iptables`/`ip6tables` switched to `legacy`, `net.ipv4.ip_forward = 1`, `DOCKER_INSECURE_NO_IPTABLES_RAW=1` set in a `docker.service` drop-in (since `CONFIG_IP_NF_RAW` is not built in `6.14.7-sm7125+`).
  * Verified default `docker0` bridge container (`172.17.0.2/16`) with outbound NAT ping and `Cgroup Driver: systemd` / `Storage Driver: overlay2`.
* **Headless OLED dashboard:** Minimal `Inter` framebuffer dashboard drawn directly to `/dev/fb0` (row-padded to exact `stride = 4352`), with `ABS_MT_TRACKING_ID` (`code 57`) touch paging across three views, `±5 px` burn-in pixel shift every 2 minutes, and redraw paused while OLED `bl_power != 0`.

---

## Layer 13c — `5 W` USB-C Source Limit, `usb0` Hotplug Rule & Runtime Fixes

* **USB-C `5 W` source cap (`mainline/dts/sm7125-realme-rmx3081.dts`):**
  * `drivers/regulator/qcom_usb_vbus-regulator.c` maps `curr_table[] = {500, 1000, 1500, 2000, 2500, 3000}` mA to `OTG_CURRENT_LIMIT_CFG (0x1152)` bits `[2:0]`.
  * Changing `pm6150_vbus` `regulator-max-microamp` from `3000000` to `1000000` (`0xf4240`) and `typec@1500/connector/source-pdos` from `0x2601912c` (`5 V / 3.0 A`) to `0x26019064` (`5 V / 1.0 A`) lowered `0x1152` from `0x05` to `0x01`, eliminating boost brownout/resets while keeping `sink-pdos` at `3.0 A` (`15 W`).
  * Exact two-property DTB diff applied across all 15 FDT slots of `out/mainline-6.14.7-layer13c-usb5w.img` (`SHA-256 8690df86ca65dffb045a3aa58da5b3bdcb7982bf3f8e423538e4b92cc20dc201`, AVB `SHA256_RSA2048`).
  * Verified sustained fallback USB power-out through a dock at `~2.31 W` on the sink side (`~2.32–2.33 W` reported by `rmx3081_battery`), with zero crashes.
* **RNDIS `usb0` hotplug recovery (`tools/99-rmx3081-usb0.rules`):**
  * When `dwc3` switches `host -> device`, `g_ether` destroys and recreates `usb0` in `state DOWN` with no IPv4 address.
  * Pure single-line udev rule (`ACTION=="add", SUBSYSTEM=="net", KERNEL=="usb0", RUN+="/usr/sbin/ip addr replace 172.16.42.1/24 dev %k", RUN+="/usr/sbin/ip link set %k up"`) restores USB RNDIS SSH immediately without custom wrapper scripts or reboots. Verified live across SSD unplug -> host reconnect.
* **Clock sync note (Ubuntu `24.04`):** `busybox-static` does not compile the `ntpd` applet; use `systemd-timesyncd` or a lightweight SNTP client calling `time.clock_settime(time.CLOCK_REALTIME, sec)` against standard NTP servers (e.g. `time.cloudflare.com`, `time.google.com`, `pool.ntp.org`) because `/dev/rtc0` resets to `1970-01-25` on boot.
* **Wi-Fi MAC note (`WCN3990`):** Neither `persist` (`sda2`) nor `WCNSS_qcom_cfg.ini` provides a `wlan_mac.bin` file (only the dummy `00:0A:F5:89:89:FF` entry), so `ath10k_snoc` logs `invalid MAC address; choosing random` on every boot. Pin a locally administered unicast address in `NetworkManager` (`802-11-wireless.cloned-mac-address`) if static DHCP leases are required.

---

## Linux `7.4` Upgrade (`sm7125-7.4.0-next-20261113`, Dec 28, 2026)

* **Base:** Upgraded from `sm7125-mainline/linux` `6.14.7` (`d7ab6144b`) to `sm7125-7.4.0-next-20261113` (`b609c8409`, `7.4.0-rc7-next-20261217-sm7125`) while keeping `/lib/modules/6.14.7-sm7125/` and the golden `6.14.7` Layer 14j boot image untouched for instant rollback.
* **Upstreamed drops:** Dropped `0006` (`hci_qca` IBS reset, now upstream in `7.4`), the `aw88261_dai_ops` hunk in `0008`, and the duplicate QG IRQs hunk in `0014`.
* **Linux `7.4` API & Kconfig migrations:**
  * Migrated `panel-samsung-ams643xy01` (`0009`) from `drm_panel_init()` to `devm_drm_panel_alloc()`.
  * Migrated `qcom_qg` (`0010`–`0011`) and `qcom_smb5_charger` (`0013`) to `psy_cfg.fwnode`, `power_supply_get_by_reference()`, and `7.4` `pm6150.dtsi` QG IRQ names (`batt-missing`, `vbat-low`, `vbat-empty`, `good-ocv`).
  * Rebased `qcom_usb_vbus` (`0017`) onto `7.4`'s per-PMIC `struct qcom_usb_vbus_reg_data`.
  * Added `0018` (`drivers/soc/qcom/ubwc_config.c`, `qcom_pd_mapper.c`, `cpufreq-dt-platdev.c`) so stock Realme ABL's `dtbo[17]` `qcom,atoll-ab` root compatible matches SM7125's `ubwc_2_0_hbb14` config (fixing `-EINVAL` on `msm-mdss` and GPU).
  * Enabled built-in `CONFIG_SOUND`/`SND`/`SND_SOC=y`, `CONFIG_POWER_SEQUENCING_QCOM_WCN=y` (fixes `hci0` boot-time `-110` TX timeouts), and `CONFIG_NETFILTER_XTABLES_LEGACY=y` + `CONFIG_IP_NF_IPTABLES_LEGACY=m` (for Docker `iptables`).
* **Live OTA verification over Wi-Fi:** Flashed `out/mainline-7.4.0-rmx3081.img` (`SHA-256 2e31903da06e505268da02ff84b4aa0fb375e2f345ef3f5b12d4ca5ee139310d`) to `/dev/disk/by-partlabel/boot` with read-back verification. Confirmed `systemd` = `running` (`0` failed units), OLED + power-button wake + torch, Adreno 618 GPU + GMU, Wi-Fi (`7.1 MB/s`), Bluetooth `hci0` UP/DOWN, `card0` + `AW88261` (`0x1852`), `HI846` + `PM8008` + `CAMSS`, `qcom-venus` (`suspended`), `0` `sync_state()` blockers, Docker `29.1.3` (`overlay2`), `wireguard.ko`, QMI `qrtr://0`, and live `qcom_qg` + `pm6150-charger` + `bq2597x-pd-ovp` + `rmx3081-pps-ctl` + `rmx3081-rev-ctl`.

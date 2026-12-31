# Hardware Status (`Linux 7.4`)

Current state on the reference device (**Realme 8 Pro / `RMX3081`**, Snapdragon 720G / `SM7125`) running **Ubuntu Server `24.04 LTS`** (`systemd` PID 1) on **`7.4.0-rc7-next-20261217-sm7125`** (`sm7125-7.4.0-next-20261113`, commit `b609c8409`).

**"Working"** means tested live across reboots on hardware, not merely probed. Historical checkpoints (`Layer 1`–`Layer 14j` and `6.14.7` notes) are archived in [history.md](history.md).

## Subsystem Matrix

| Subsystem | Status | Details |
| :--- | :---: | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot (15-slot DTB + `abl_compat_stubs.dtsi`), internal UFS `PARTLABEL=ubuntu` / `userdata` (`~200 MiB/s`), microSD fallback |
| OLED Display (`1080×2400`) | Working | `panel-samsung-ams643xy01` (`0009`, `devm_drm_panel_alloc()`), `msm_dpu`, backlight `ae94000.dsi.0`, Layer 12e power-button wake fix |
| GPU (Adreno 618) | Working | Freedreno (`GLES 3.2`); `a615_zap.mbn` (`a0=0`) with SHM Bridge disabled (`0007`) and `qcom,atoll-ab` UBWC match (`0018`) |
| Touch & Keys | Working | `ft5426` touch (kept in Active Mode), power button (`pm8941_pwrkey`, short-press OLED toggle / double-press torch), Vol Up/Down |
| Wi-Fi (`WCN3990`) | Working | `ath10k_snoc`, auto-connect via `NetworkManager` (`2.4` / `5 GHz`), `wifi.powersave = 2`, PMF/ADDBA stall fix (`0015`) |
| Bluetooth (`WCN399x`) | Working | `hci0` + `bluetoothd`, BLE GATT & BR/EDR PAN; `hci_qca` IBS reset upstream in `7.4` |
| USB-C / Fixed PD | Working | Dual-role Type-C, native `9 V / 3 A` (`27 W`) fixed USB-PD, OTG host, RNDIS `usb0` hotplug recovery (`configs/udev/99-rmx3081-usb0.rules`) |
| USB-PD PPS (`SC8541`) | Working | In-kernel `sc8541-charger` (`0016`/`0019`) + `rmx3081-pps-chg`/`ctl`; verified `40.9 W` USB-C / `38.6 W` (`8.64 A` IBAT) |
| SuperVOOC / SuperDart | Working | Native `RT5125` (`i2c-5 @ 0x0e`) + `SC8541` (`rmx3081-vooc-chg`/`ctl`); verified `0x14` 65 W brick peaking `39.32 W` / `8.67 A` IBAT |
| Reverse USB-C (`15 W`) | Working | Writable `otg_current_limit` (`0017`, `500 mA` steps) + `rmx3081-rev-guard`/`ctl` with `SC8541` `EN_OTG \| ACDRV2` OVP bypass (verified `10.95 W` / `2.71 A`) |
| Battery / Primary Charger | Working | DT `simple-battery` (56×5 OCV LUT, `R_int = 95 mΩ`), `qcom_qg` (`0010`–`0011`, SDAM persistence, 10 A ADC subtype), `qcom_smb5_charger` (`0012`–`0014`, `4.45 V` FV, `250 mA` ITERM, AC passthrough) |
| Audio (`ADSP` / `WCD9375`) | Working | `remoteproc1` running, SoundWire `card0` (`Realme-8-Pro`), PipeWire |
| Loudspeaker (`AW88261`) | Working | `i2c0@0x35` over `TERTIARY_MI2S_RX`, PID `0x1852` patch (`0008`), audible playback with `aw88261_acf.bin` |
| Ultrawide Camera (`HI846`) | Working | `PM8008` (`0002`) + CCI0 + CAMSS/CSIPHY1; 4-lane `3264×2448` (8MP) & `1632×1224` packed 10-bit RAW via `rmx3081-cam-snap` |
| Video Codec (`qcom-venus`) | Working | `/dev/video12` (1080p decode: `H.264` ~79 FPS, `HEVC` ~81 FPS), `/dev/video13` (encode: `H.264` ~76 FPS, `HEVC` ~82 FPS), runtime PM `suspended` when idle |
| Power Management | Working | PSCI OSI `cpuidle`, `QCOM_ICC_BWMON`, `0` `sync_state()` blockers, `s2idle` suspend/resume verified |
| Docker / Containers | Working | Docker `29.1.3`, `cgroup2`, `overlay2`, full `docker0` bridge + NAT (`iptables` legacy + `DOCKER_INSECURE_NO_IPTABLES_RAW=1`) |
| Haptics / Flash / RGB LED | Working | `pm6150_vib`, `pm6150l_flash`, PM6150L `rgb:status` (LPG 1/2/3) |
| Thermals / RTC | Working | `qcom-tsens`, PMIC zones, `batt_therm` ADC, `/dev/rtc0` + SNTP sync (`rmx3081-ntp-sync`) |
| USB Wi-Fi / Ethernet | Configured, untested on hardware | Built-in `MT7601U` (`148f:7601`) & `AX88179/AX88178A`; physical USB-host adapter link test pending |
| Cellular / Modem / GPS | Partial | `remoteproc0` + `rmtfs` + `qrtr` live; QMI `online` RF & LTE/GSM network scan verified (no SIM); `rmnet_ipa0` data / `ModemManager` pending |
| Main / Macro / Depth / Front Cameras | Not started | Only `HI846` ultrawide is wired |
| IIO Sensors & Fingerprint | Not started | Accelerometer, gyro, proximity, ALS, and fingerprint reader not yet wired |

## Known Limitations & Issues

- **Random Wi-Fi MAC on boot:** `persist` lacks `wlan_mac.bin`, so `ath10k_snoc` assigns a random MAC each boot unless pinned in NetworkManager (`802-11-wireless.cloned-mac-address`).
- **Placeholder Bluetooth address:** `&uart3` supplies the locally administered placeholder `02:00:00:00:00:01` so BlueZ configures `hci0` automatically.
- **No-op panel sleep/wake (`0009`):** `ams643xy01_disable()` / `ams643xy01_unprepare()` skip `DISPLAY_OFF` / `ENTER_SLEEP_MODE` and reset assertion as a Layer 12e wake workaround; clean DSI sleep/wake and a DT YAML binding are still pending before upstreaming.
- **RTC resets to `1970-01-25` on boot:** time is restored over the network by `rmx3081-ntp-sync` (SNTP).
- **ABL compatibility workarounds (`0007`, `0018`):** required because Realme's ABL applies `dtbo[17]` and overwrites `/compatible` to `qcom,atoll-ab*`. These are not upstreamable and would only be retired by chainloading U-Boot.
- **Custom regulator sysfs (`0017`):** `otg_current_limit` / `otg_enabled` remain in-repo because upstream `regulator` maintainers generally reject custom sysfs control knobs.
- **Cellular data untested without SIM:** QMI modem RF scan works, but `rmnet_ipa0` packet data, SMS, and voice calls are not yet implemented/verified.
- **Legacy `I2C_SLAVE_FORCE` fallback in charging daemons:** `rmx3081-pps-chg` and `rmx3081-rev-guard` prefer `/sys/class/power_supply/sc8541-charger/` on `7.4` kernels and only fall back to `/dev/i2c-5` (`0x65`) when the kernel driver is absent.
- **Unauthenticated rescue shell & default rootfs password:** see [SECURITY.md](../SECURITY.md).

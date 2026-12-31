# Kernel Patch Series (`mainline/patches/`)

Applied idempotently against `sm7125-mainline/linux` (`sm7125-7.4.0-next-20261113`,
commit `b609c8409`) by [`mainline/build_boot.sh`](../build_boot.sh).

For upstreaming status, DCO sign-off requirements, and mailing-list steps, see
[UPSTREAMING.md](../../UPSTREAMING.md).

| File | Summary | Upstream Status |
| :--- | :--- | :--- |
| `0002-mfd-qcom-pm8008-allow-regulator-only-without-irq.patch` | Allows `qcom-pm8008` regulator-only probe without IRQ | Covered upstream (`v11 7/8` carries `Reviewed-by:`) |
| `0003-media-i2c-hi846-check-selected-mode-lane-table.patch` | Validates newly selected mode's lane table in `hi846` | Submitted (`linux-media` `[PATCH 2/2]`) |
| `0004-media-i2c-hi846-clear-positive-pm-success.patch` | Clears positive `pm_runtime_get_if_in_use()` return | Submitted (`linux-media` `[PATCH 1/2]`) |
| `0005-media-i2c-hi846-add-3264x2448-8mp-mode.patch` | Adds 4-lane `3264x2448` 8MP mode to `hi846` | Upstreamable |
| `0007-firmware-qcom-tzmem-blacklist-atoll-ab-for-rmx3081.patch` | Blacklists `qcom,atoll-ab` for RMX3081 ABL `dtbo[17]` | Keep in-repo (ABL workaround) |
| `0008-asoc-aw88261-support-0x1852-and-dai-ops.patch` | `aw88261` PID `0x1852`, boost/reset fixes (`dai_ops` upstream in `7.4`) | Core `soc-dai.c` NULL fix submitted (`linux-sound` `[PATCH v2]`) |
| `0009-drm-panel-add-samsung-ams643xy01.patch` | Samsung `AMS643XY01` OLED panel driver (`devm_drm_panel_alloc()`, Layer 12e wake fix) | Upstreamable after cleanup & binding |
| `0010-power-supply-qcom_qg-support-10a-adc-subtype.patch` | Detects PM6150 `QG_ADC_IBAT_10A` (`0x04`) vs `5A` (`0x03`) LSB scaling | Waiting on upstream `qcom_qg` merge in `linux-next` |
| `0011-power-supply-qcom_qg-add-dt-ocv-fuel-gauge-sdam-irqs.patch` | Upgrades `qcom_qg` with standard current sign, DT `battery.yaml` OCV/R_int fuel gauge, averaged S2 coulomb counting, hardware `Full` convergence + fast upward capacity learning, load-scaled SDAM persistence, debounced empty cutoff, external-CP `Charging` status, and QG IRQs | Upstreamable (`sm7125-mainline` / `linux-next`) |
| `0012-dt-bindings-power-supply-add-qcom-pm6150-charger.patch` | Adds `qcom,pm6150-charger.yaml` DT binding schema | Upstreamable with `0013` |
| `0013-power-supply-add-qcom-pm6150-smb5-charger.patch` | Adds DT-bound in-kernel `qcom_smb5_charger` driver (IRQs, `4.45 V` FV ceiling, hardware ADC ITERM `0x1067–0x1068` programming, JEITA, `75/83/90/98 °C` `pm6150-thermal` die throttling, `tcpm` PD ICL sync, `current_now` 5× fix, `charge_behaviour`, `charge_control_*` AC passthrough) | Upstreamable (`linux-pm` / `sm7125-mainline`) |
| `0014-arm64-dts-qcom-pm6150-add-charger-usbin-adc-qg-irqs.patch` | Adds `pm6150_smb5` and USBIN ADC5 channels to `pm6150.dtsi` (QG IRQs upstream in `7.4`) | Upstreamable with `0012`–`0013` |
| `0015-wifi-ath10k-set-pmf-peer-flag-on-wcn3990.patch` | Sets `WMI_TLV_PEER_PMF` on `WCN3990` even when `firmware-5.bin` omits `mfp` bit (fixes WPA3/PMF `ADDBA` `102 ms` TX stalls) | Upstream backport (Shunsuke Nagashima / `ath-next`) |
| `0016-dt-bindings-power-supply-add-southchip-sc8541.patch` | Adds `"southchip"` vendor prefix and `southchip,sc8541.yaml` DT binding schema | Upstreamable with `0019` (`linux-pm` / `devicetree`) |
| `0017-regulator-qcom-usb-vbus-add-otg-current-limit-sysfs.patch` | Exposes writable `otg_current_limit` (`500 mA` steps, clamped to DT `[min_uA, max_uA]`) and read-only `otg_enabled` sysfs attributes on `qcom-usb-vbus-regulator` for live reverse-charging throttling | Keep in-repo (custom sysfs) |
| `0018-soc-qcom-match-atoll-ab-abl-compatible-for-rmx3081.patch` | Matches Realme ABL `dtbo[17]` `qcom,atoll-ab` / `qcom,atoll-ab-idp` root compatible in `7.4` `ubwc_config.c`, `qcom_pd_mapper.c`, and `cpufreq-dt-platdev.c` | Keep in-repo (ABL workaround) |
| `0019-power-supply-add-southchip-sc8541-charger.patch` | Adds full Southchip `SC8541` (`5-0065`) switched-capacitor charge-pump `power_supply` driver (`regmap`, PD/QC bypass on probe/shutdown, live VBUS/IBUS/VOUT/VBAT/TDIE ADC telemetry, `mode` switching `bypass`/`2to1_init`/`2to1`/`1to1`/`otg_bypass`, 5 s HW WDT) | Upstreamable (`linux-pm`, `checkpatch` clean) |

*(Former `0001` was removed when in-kernel `qcom_qg` took ownership of the single `SCOPE=System` battery PSY; former `0006` (`hci_qca` IBS reset) was dropped after merging upstream in Linux `7.4`.)*

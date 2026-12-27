# Kernel Patch Series (`mainline/patches/`)

Applied idempotently against `sm7125-mainline/linux` (`6.14.7`, commit
`d7ab6144b`) by [`mainline/build_layer2.sh`](../build_layer2.sh).

For upstreaming status, DCO sign-off requirements, and mailing-list steps, see
[UPSTREAMING.md](../../UPSTREAMING.md).

| File | Summary | Upstream Status |
| :--- | :--- | :--- |
| `0001-power-supply-qcom_qg-expose-scope-device.patch` | Sets `POWER_SUPPLY_PROP_SCOPE = Device` on `qcom_qg` | Downstream companion |
| `0002-mfd-qcom-pm8008-allow-regulator-only-without-irq.patch` | Allows `qcom-pm8008` regulator-only probe without IRQ | Upstreamable (needs DCO) |
| `0003-media-i2c-hi846-check-selected-mode-lane-table.patch` | Validates newly selected mode's lane table in `hi846` | Upstreamable (minor rework + DCO) |
| `0004-media-i2c-hi846-clear-positive-pm-success.patch` | Clears positive `pm_runtime_get_if_in_use()` return | Upstreamable (best first fix) |
| `0005-media-i2c-hi846-add-3264x2448-8mp-mode.patch` | Adds 4-lane `3264x2448` 8MP mode to `hi846` | Upstreamable (needs DCO) |
| `0006-bluetooth-hci-qca-reset-ibs-state-on-power-off.patch` | Resets WCN3990 IBS state on `qca_power_shutdown()` | Upstream backport (Birk Skyum) |
| `0007-firmware-qcom-tzmem-blacklist-atoll-ab-for-rmx3081.patch` | Blacklists `qcom,atoll-ab` for RMX3081 ABL `dtbo[17]` | Upstreamable (RFC + DCO) |
| `0008-asoc-aw88261-support-0x1852-and-dai-ops.patch` | `aw88261` PID `0x1852`, `dai_ops`, boost/reset fixes | Upstreamable (split + DCO) |
| `0009-drm-panel-add-samsung-ams643xy01.patch` | Samsung `AMS643XY01` OLED panel driver (Layer 12e wake fix) | Upstreamable after cleanup & binding |
| `0010-power-supply-qcom_qg-support-10a-adc-subtype.patch` | Detects PM6150 `QG_ADC_IBAT_10A` (`0x04`) vs `5A` (`0x03`) LSB scaling | Upstreamable to `sm7125-mainline/linux` |

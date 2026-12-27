# rmx3081_battery_status

RMX3081 fuel gauge and battery status shim (`v3.3`) for mainline Linux and UPower.

- Concept and status/scope architecture credit:
  <https://github.com/asidko/pm6150-charger-mainline> (`joyeuse_battery_shim`,
  GPL-2.0)
- License: GNU GPL v2 (see `LICENSE` and the source `SPDX-License-Identifier`)

## Overview

Mainline `qcom_qg` computes `CAPACITY` via a linear interpolation of raw
`VOLTAGE_NOW` between `3.40 V` and `4.45 V`, which jumps whenever charging or
load current changes, and its `VOLTAGE_OCV` property can return a stale
`3702800 uV` value. `rmx3081_battery_status` `v3.3` builds a coulomb-counter
fuel gauge on top of `qcom_qg`'s real hardware telemetry:

- **Factory 56-point OCV profile:** Embeds the `RMX3081` (`206B1`)
  `pc-temp-v1-lut` (56 SOC points across `0, 10, 25, 40, 50 °C`) and
  `fcc1-temp-lut` (`4321–4543 mAh`, `4505 mAh` at `25 °C`) with bilinear
  interpolation.
- **Stale `VOLTAGE_OCV` guard:** Defaults to `use_pon_ocv=N` and rejects any
  PON OCV value differing by more than `150 mV` from live IR-compensated
  `(V_now, I_now)`.
- **Live `CURRENT_NOW` integration:** Integrates instantaneous `CURRENT_NOW`
  (rather than `qcom_qg`'s slower `20–30+ s` FIFO `CURRENT_AVG`) over exact
  `ktime_get_boottime_ns()` deltas with sub-µAh remainder tracking.
- **Measured DC internal resistance:** Default `batt_r_int_mohm=95`
  (validated via multi-step load regression `R² = 0.988` and charge-step
  symmetry with true `QG_ADC_IBAT_10A` 305.176 µA/LSB current scaling).
- **Time-gated monotonic rest correction, taper & empty cutoff:** Applies drift
  correction only at rest (`|I| < 250 mA`, once every `10 s`) and never pulls
  SOC upward while discharging (preventing post-unplug climbs) or downward while
  charging. Converges to `100% Full` above `4.39 V` (`<100 mA` taper) and clamps
  to `0%` at `3.20 V` while discharging (matching stock `qcom,vbatt-cutoff-mv`).
- **Dynamic capacity auto-learning (`auto_learn=Y`):** Automatically measures
  and refines aged cell capacity (clamped `50–105%` of design, 75/25 EMA) on
  qualifying charge cycles starting at `≤ 20%` and finishing at full taper. No
  hardcoded per-device capacity is required; userspace can persist
  `learned_full_uah` across reboots.
- **UPower status synthesis:** Normalizes current sign to kernel convention
  (`positive = charging`) and derives `STATUS` from Type-C `ONLINE` plus
  hysteresis.

The companion `qcom_qg` `POWER_SUPPLY_PROP_SCOPE = Device` patch lives in
`mainline/patches/0001-power-supply-qcom_qg-expose-scope-device.patch` and
keeps UPower from treating the raw gauge as a second system battery.

## Module Parameters

- `qg_current_sign` (default `-1`): multiplier converting Qualcomm raw current
  to kernel convention (`positive = charging`). Pass `-2` on unpatched `qcom_qg`
  kernels lacking `0010` (`QG_ADC_IBAT_10A` 2× scaling).
- `batt_r_int_mohm` (default `95`): battery DC internal resistance in `mΩ`.
- `learned_full_uah` (default `0`): persisted learned capacity at `25 °C` in
  `µAh` (`0` = factory `4505000`; automatically refined by `auto_learn`).
- `auto_learn` (default `Y`): dynamically learn aged cell capacity on full
  charge cycles starting `≤ 20%`.
- `full_uah_override` (default `0`): optional fixed capacity lock at `25 °C` in
  `µAh` (`0` = auto/learned; non-zero disables `auto_learn`).
- `seed_capacity_pct` (default `-1`): optional initial SOC seed (`0..100`) for
  userspace reboot restore (`-1` = auto from IR-compensated OCV).
- `use_pon_ocv` (default `N`): allow `VOLTAGE_OCV` seeding when within `150 mV`
  of live IR-compensated `V_now`.
- `tcpm_psy_name`: TCPM source `power_supply` name used for `ONLINE` detection.
- `sim_online` and `sim_current_ua`: test-only overrides; defaults leave normal
  operation unchanged.

## Build

```sh
make KDIR=/path/to/6.14.7-sm7125-build-tree
```

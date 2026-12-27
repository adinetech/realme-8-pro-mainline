# rmx3081_battery_status

RMX3081 fuel gauge and battery status shim (`v3.2`) for mainline Linux and UPower.

- Concept and status/scope architecture credit:
  <https://github.com/asidko/pm6150-charger-mainline> (`joyeuse_battery_shim`,
  GPL-2.0)
- License: GNU GPL v2 (see `LICENSE` and the source `SPDX-License-Identifier`)

## Overview

Mainline `qcom_qg` computes `CAPACITY` via a linear interpolation of raw
`VOLTAGE_NOW` between `3.40 V` and `4.45 V`, which jumps whenever charging or
load current changes, and its `VOLTAGE_OCV` property can return a stale
`3702800 uV` value. `rmx3081_battery_status` `v3.2` builds a coulomb-counter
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
- **Time-gated rest correction & taper pull:** Applies drift correction only at
  rest (`|I| < 250 mA`, rate-limited to once every `10 s`) and full-charge
  taper convergence above `4.41 V` (`0 < I < 200 mA`).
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
- `full_uah_override` (default `0`): optional aged full-charge capacity at
  `25 °C` in `µAh` (`0` = auto from `qcom_qg` / `4505000`).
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

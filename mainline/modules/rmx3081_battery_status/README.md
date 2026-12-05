# rmx3081_battery_status

RMX3081-specific battery status shim for mainline Linux and UPower.

- Concept and status/scope architecture:
  <https://github.com/asidko/pm6150-charger-mainline> (`joyeuse_battery_shim`,
  GPL-2.0)
- License: GNU GPL v2 (see `LICENSE` and the source `SPDX-License-Identifier`)

This implementation intentionally omits the upstream joyeuse battery OCV
curve, capacity smoothing, and monotonicity filtering. It forwards the
RMX3081's real `qcom_qg` voltage, capacity, temperature, and charge-full
values unchanged, normalizes only the current-sign convention, and
synthesizes `STATUS` from Type-C input presence plus actual battery
current with hysteresis.

The companion `qcom_qg` `POWER_SUPPLY_PROP_SCOPE = Device` patch lives in
`mainline/patches/` and keeps UPower from treating the raw gauge as a second
system battery.

Runtime parameters:

- `qg_current_sign` (default `-1`): converts Qualcomm raw current to the
  kernel convention, positive = current into the battery.
- `tcpm_psy_name`: TCPM source power_supply used for `ONLINE` detection.
- `sim_online` and `sim_current_ua`: test-only overrides; defaults leave
  normal operation unchanged.
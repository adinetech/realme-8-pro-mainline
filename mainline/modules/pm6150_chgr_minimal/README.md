# pm6150_chgr_minimal

Out-of-tree PM6150 SMB5 charger helper for mainline Linux, vendored for the
RMX3081 Layer 4 boot image.

- Upstream: <https://github.com/asidko/pm6150-charger-mainline>
- Upstream path: `kernel/pm6150_chgr_minimal/pm6150_chgr_minimal.c`
- Upstream version: `0.4`
- License: GNU GPL v2 (see `LICENSE` and the source `SPDX-License-Identifier`)
- Upstream author credit is retained in the source as
  `MODULE_AUTHOR("alex / joyeuse mainline")`.

Based on the verified upstream v0.4 driver, with two small RMX3081 extensions:

- Optional `fv_mv` module parameter (default `0` = leave hardware default;
  clamped `3600..4440 mV`) to configure `FLOAT_VOLTAGE_CFG (0x1070)` (e.g.
  `fv_mv=4400` → `0x50` for a 50 mV longevity margin under the `4.45 V` cell
  rating).
- `term_capacity` reads calibrated `rmx3081_battery/capacity` first, falling
  back to `qcom_qg/capacity` when the shim is not loaded.

Runtime parameters used on RMX3081:

```
enable_writes=1 reassert_period_ms=1000 icl_ma=3000 fcc_ma=3000 fv_mv=4400 term_capacity=100
```

Software JEITA protection remains active (`10/15/45/50 °C` bands).

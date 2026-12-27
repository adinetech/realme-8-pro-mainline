# pm6150_chgr_minimal

Out-of-tree PM6150 SMB5 charger helper for mainline Linux, vendored for the
RMX3081 Layer 4 boot image.

- Upstream: <https://github.com/asidko/pm6150-charger-mainline>
- Upstream path: `kernel/pm6150_chgr_minimal/pm6150_chgr_minimal.c`
- Upstream version: `0.4`
- License: GNU GPL v2 (see `LICENSE` and the source `SPDX-License-Identifier`)
- Upstream author credit is retained in the source as
  `MODULE_AUTHOR("alex / joyeuse mainline")`.

The source file is unmodified from the verified upstream v0.4 driver. This
repository only adds the build integration and boot-time loading policy.

Runtime parameters used by the Layer 4 initramfs:

```
enable_writes=1 reassert_period_ms=1000 term_capacity=100
```

`icl_ma` and `fcc_ma` are left at the driver defaults (`1800` and `2000` mA)
with the driver's software JEITA protection active.

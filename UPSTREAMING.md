# Upstreaming Guide (`RMX3081` / `SM7125`)

This repository is a **porting/build repo** targeting `sm7125-mainline/linux` (`sm7125-7.4.0-next-20261113`, commit `b609c8409`, `7.4.0-rc7-next-20261217-sm7125`). You do **not** send this repository's Git history to the Linux kernel — instead, each upstreamable change is rebased onto `linux-next` (or the relevant maintainer tree) and emailed as a focused plain-text patch series via `b4` or `git send-email`.

> **Important (DCO & attribution rule):** Every patch in this repository carries explicit authorship (`From:`) and [Developer Certificate of Origin](https://developercertificate.org/) (`Signed-off-by:`) tags.
> - **Original author (`Adine Vikash <hello@adinetech.com>`):** patches `0002`–`0005`, `0007`–`0014`, `0016`–`0019`, and `mainline/dts/sm7125-realme-rmx3081.dts`.
> - **Upstream backports (credit preserved, do NOT resubmit as new work):** `0015` (Shunsuke Nagashima). *(Former `0006` by Birk Skyum merged upstream in Linux `7.4` and was dropped.)*
> - **If a third-party contributor rebases or forwards any patch from this repo upstream**, you **must** preserve the original `From:` and `Signed-off-by:` tags per the Linux kernel DCO (add your own `Co-developed-by:` if you made substantial changes, followed by your own `Signed-off-by:` below the original one — never overwrite original authorship).

## Patch Inventory & Upstream Status

### `mainline/patches/` (active series applied by `mainline/build_boot.sh`)

| Patch | Change | Status | Notes / Action Needed |
| :--- | :--- | :--- | :--- |
| `0002-mfd-qcom-pm8008-allow-regulator-only-without-irq.patch` | Allows `qcom-pm8008` regulator-only probe without IRQ | **Covered upstream (`v11 7/8` carries `Reviewed-by:`)** | Covered by Kamal Wadhwa / Konrad Dybcio's `[PATCH v11 7/8] mfd: qcom-pm8008: Tolerate missing interrupt`; RMX3081 PM8008 context + `Reviewed-by: Adine Vikash <hello@adinetech.com>` accepted on [lore.kernel.org](https://lore.kernel.org/linux-arm-msm/20261228131825.26162-1-hello@adinetech.com/) and carried in `v10`/`v11`. Keep in-repo for `7.4` until merged. |
| `0003-media-i2c-hi846-check-selected-mode-lane-table.patch` | Validates newly selected mode's lane table in `hi846` | **Submitted (`linux-media` `[PATCH 2/2]`)** | Live on [lore.kernel.org](https://lore.kernel.org/linux-media/20261227121031.66191-1-hello@adinetech.com/) (`Fixes: e8c0882685f9`); carries the submitted `linux-media` `[PATCH 2/2]` version, waiting on review. |
| `0004-media-i2c-hi846-clear-positive-pm-success.patch` | Clears positive `pm_runtime_get_if_in_use()` return in `hi846` | **Submitted (`linux-media` `[PATCH 1/2]`)** | Live on [lore.kernel.org](https://lore.kernel.org/linux-media/20261227121031.66191-1-hello@adinetech.com/) (`Fixes: 04fc06f6dc15`); carries the submitted `linux-media` `[PATCH 1/2]` version (`ret = 0` at `pm_runtime_get_if_in_use()` call site), waiting on review. |
| `0005-media-i2c-hi846-add-3264x2448-8mp-mode.patch` | Adds 4-lane `3264x2448` 8MP mode to `hi846` | **Upstreamable** | Applies cleanly on `7.4`; verify register table formatting & `link_freq` handling before submitting to `linux-media`. |
| `0007-firmware-qcom-tzmem-blacklist-atoll-ab-for-rmx3081.patch` | Adds `qcom,atoll-ab` / `qcom,atoll-ab-idp` to `qcom_tzmem_blacklist[]` | **Keep in-repo (ABL workaround)** | `"qcom,sm7125"` is already in upstream `qcom_tzmem_blacklist[]`; `"qcom,atoll-ab"` is an undocumented downstream codename injected by Realme's ABL `dtbo[17]` (not acceptable in `linux-arm-msm` — would be superseded by chainloading U-Boot). |
| `0008-asoc-aw88261-support-0x1852-and-dai-ops.patch` | `aw88261`: PID `0x1852`, skip boost wipe, soft-reset on start (`dai_ops` now upstream in `7.4`) | **Partially submitted (`linux-sound` `[PATCH v2]`)** | Upstream `7.4` `aw88261.c` already includes `aw88261_dai_ops` (hunk dropped). Core `dai->driver->ops` NULL-pointer fix in `sound/soc/soc-dai.c` (`Fixes: 479914ed779d`) submitted to `linux-sound` ([lore.kernel.org](https://lore.kernel.org/linux-sound/20261227124353.69535-1-hello@adinetech.com/)). Remaining `aw88261` PID `0x1852` / boost / restart pieces can be split and sent next. |
| `0009-drm-panel-add-samsung-ams643xy01.patch` | Adds `samsung-ams643xy01` OLED panel driver (migrated to `devm_drm_panel_alloc()` for `7.4`) | **Upstreamable after cleanup** | Needs YAML DT binding (`Documentation/devicetree/bindings/display/panel/`), removal of unused `ams643xy01_off()` (or restoring proper DSI sleep/wake instead of the Layer 12e no-op workaround), and dropping noisy `dev_info()` calls. |
| `0010-power-supply-qcom_qg-support-10a-adc-subtype.patch` | Reads `PERPH_SUBTYPE (0x05)` in `qcom_qg` to select `152588` (5A) vs `305176` (10A) nA/LSB | **Reported on `linux-pm` (`qcom_qg` `[PATCH 2/5]`)** | Rebased onto `7.4`'s rewritten `qcom_qg.c` (which still hardcodes `152588LL`). Verified live on RMX3081 (`0x4805 = 0x04`, `QG_ADC_IBAT_10A`); fixes 2× current/mAh under-reporting on all 10A PM6150 boards. Replied with real-hardware findings + inline diff on Val Packett / Marc Lainez's `[PATCH 2/5]` thread ([lore.kernel.org](https://lore.kernel.org/linux-pm/20261231084622.27803-1-hello@adinetech.com/)) to fold into `v2` or send as a follow-up once merged (earlier [PR #13](https://github.com/sm7125-mainline/linux/pull/13) and [PR #14](https://github.com/sm7125-mainline/linux/pull/14) on `sm7125-mainline/linux` were closed). |
| `0011-power-supply-qcom_qg-add-dt-ocv-fuel-gauge-sdam-irqs.patch` | Standard current sign, DT `battery.yaml` multi-temp OCV/R_int fuel gauge, averaged S2 coulomb counting, load-scaled PMIC SDAM persistence, debounced empty cutoff, external-CP `Charging` status, QG IRQs | **Upstreamable (`sm7125-mainline` / `linux-next`)** | Rebased onto `7.4` (`pm6150.dtsi` IRQ names `"batt-missing"`/`"vbat-low"`/`"vbat-empty"`/`"good-ocv"`, `psy_cfg.fwnode`, `power_supply_get_by_reference()`). Eliminates the out-of-tree `rmx3081_battery_status` shim and former `0001` hack. |
| `0012-dt-bindings-power-supply-add-qcom-pm6150-charger.patch` | DT YAML schema `qcom,pm6150-charger.yaml` | **Upstreamable (with `0013`)** | Validate with `make dt_binding_check` on `linux-next`; send with `0013`–`0014` to `linux-pm` & `devicetree`. |
| `0013-power-supply-add-qcom-pm6150-smb5-charger.patch` | In-kernel `qcom_smb5_charger` (`CONFIG_CHARGER_QCOM_SMB5`): SMB5 IRQs, DT `monitored-battery` limits, JEITA, `charge_behaviour` & `charge_control_*` AC passthrough | **Upstreamable (RFC)** | Rebased onto `7.4` (`psy_cfg.fwnode`); replaces out-of-tree `pm6150_chgr_minimal`. |
| `0014-arm64-dts-qcom-pm6150-add-charger-usbin-adc-qg-irqs.patch` | Adds `pm6150_smb5` and USBIN ADC5 channels (`channel@7`–`8`) to `pm6150.dtsi` | **Upstreamable (with `0012`–`0013`)** | QG IRQs are now upstream in `7.4` `pm6150.dtsi` (hunk dropped). Uses label `pm6150_smb5` (avoids RMX3081 ABL `pm6150_charger` stub collision); validate with `make dtbs_check`. |
| `0015-wifi-ath10k-set-pmf-peer-flag-on-wcn3990.patch` | Sets `WMI_TLV_PEER_PMF` on `WCN3990 hw1.0` even when `firmware-5.bin` omits `mfp` bit | **Upstream backport — DO NOT resubmit** | Based on **Shunsuke Nagashima's** upstream `ath-next` fix (`Fixes: 90eceb3b5fb0`); still not yet in `sm7125-7.4.0-next-20261113`, verified live on RMX3081 `7.4`. |
| `0016-dt-bindings-power-supply-add-southchip-sc8541.patch` | Adds `"southchip"` vendor prefix and `southchip,sc8541.yaml` DT binding schema | **Upstreamable (with `0019`)** | Validate with `make dt_binding_check` on `linux-next`; send with `0019` to `linux-pm` & `devicetree` (passes `checkpatch.pl` with 0 errors / 0 warnings). |
| `0017-regulator-qcom-usb-vbus-add-otg-current-limit-sysfs.patch` | Adds writable `otg_current_limit` and read-only `otg_enabled` sysfs on `qcom-usb-vbus-regulator` | **Keep in-repo** | Rebased onto `7.4` per-PMIC `struct qcom_usb_vbus_reg_data`. Powers runtime `5 V / 3 A` reverse-charge throttling (`tools/rmx3081-rev-guard`). Upstream `regulator` maintainers generally reject custom sysfs control attributes. |
| `0018-soc-qcom-match-atoll-ab-abl-compatible-for-rmx3081.patch` | Matches Realme ABL `dtbo[17]` `qcom,atoll-ab` / `qcom,atoll-ab-idp` root compatible in `7.4` `ubwc_config.c`, `qcom_pd_mapper.c`, and `cpufreq-dt-platdev.c` | **Keep in-repo (ABL workaround)** | Companion to `0007` required on `7.4+` where `qcom_ubwc_config_get_data()` matches root `/compatible` via `of_machine_get_match_data()`; would be superseded by chainloading U-Boot. |
| `0019-power-supply-add-southchip-sc8541-charger.patch` | Adds Southchip `SC8541` (`5-0065`) switched-capacitor 2:1/1:1 charge-pump `power_supply` driver (`CONFIG_CHARGER_SC8541`) | **Upstreamable (`linux-pm`)** | Not present in upstream Linux or `lore.kernel.org/linux-pm`. Uses `regmap`, `devm_power_supply_register()`, clean probe/resume/shutdown PD/QC pass-through, live ADC telemetry (`VBUS`/`IBUS`/`VOUT`/`VBAT`/`TDIE`), and mode/WDT control (`W=1` and `checkpatch.pl` clean). |

*(Former `0006-bluetooth-hci-qca-reset-ibs-state-on-power-off.patch` by Birk Skyum merged upstream in Linux `7.4` and was dropped from `mainline/patches/`.)*

### `mainline/dts/` & `mainline/modules/`

- **`mainline/dts/sm7125-realme-rmx3081.dts`** — Canonical board DTS for this repo (`Copyright (c) 2026 Adine Vikash`). For upstreaming, drop the `#include "abl_compat_stubs.dtsi"` line, add `realme,rmx3081` to `Documentation/devicetree/bindings/arm/qcom.yaml`, and validate with `make dt_binding_check` and `make dtbs_check` on `linux-next`.
- **`mainline/dts/abl_compat_stubs.dtsi`** — Bootloader overlay compatibility stubs only. **Do not submit upstream.**
- **`mainline/modules/pm6150_chgr_minimal/`** — Vendored upstream driver by `asidko/pm6150-charger-mainline` (legacy Layer 13c only, superseded by in-kernel `0012`–`0014`). **Do not submit upstream.**
- **`mainline/modules/rmx3081_battery_status/`** — Legacy out-of-tree fuel gauge shim kept only for Layer 13c kernels (superseded by DT `simple-battery` OCV tables + in-kernel `qcom_qg` `0010`–`0011`). **Do not submit upstream.**

---

## Step-by-Step: Submitting Your First Upstream Patch

Suggested starting order: **`0004` (`hi846` PM return fix)** or **`0002` (`qcom-pm8008` regulator-only)** — both are tiny, easy to review, and clearly independent.

1. **Clone `linux-next` separately** (outside this repository):

   ```sh
   git clone --depth=50 https://git.kernel.org/pub/scm/linux/kernel/git/next/linux-next.git
   cd linux-next
   git checkout -b hi846-pm-fix
   ```

2. **Apply and rebase the patch onto current upstream code (preserving original authorship):**

   ```sh
   git am /path/to/realme-8-pro-mainline/mainline/patches/0004-media-i2c-hi846-clear-positive-pm-success.patch
   # If git am rejects the patch (no index line), apply with `patch -p1 < ...`,
   # resolve conflicts, and commit preserving the original `From:` and `Signed-off-by:`
   # tags (append your own `Co-developed-by:` / `Signed-off-by:` if forwarding someone
   # else's patch — never strip the original author's DCO sign-off).
   ```

3. **Run kernel checks & compile-test:**

   ```sh
   git format-patch -1 -o /tmp/out-patch
   ./scripts/checkpatch.pl --strict /tmp/out-patch/0001-*.patch
   ./scripts/get_maintainer.pl /tmp/out-patch/0001-*.patch
   ```

   For DTS or binding patches, also run:

   ```sh
   make ARCH=arm64 dt_binding_check DT_SCHEMA_FILES=...
   make ARCH=arm64 dtbs_check DT_SCHEMA_FILES=...
   ```

4. **Send as plain-text email** (not a GitHub PR):
   - Recommended tool: [`b4`](https://b4.docs.kernel.org/) (`b4 prep` / `b4 send`) or `git send-email`.
   - Test by sending to yourself first with `--to=you@example.com` to confirm formatting and threading.
   - Send to the maintainers and mailing lists listed by `./scripts/get_maintainer.pl`.

5. **Iterate through review:**
   - Track replies in your email client or on [lore.kernel.org](https://lore.kernel.org/).
   - Address feedback, test on hardware, add `v2` (`git format-patch -v2`) with a changelog below `---`, and resend.

# Notice: Credits, Origins & Licensing

Copyright for each component remains with its respective author(s). Original
code written for this repository is licensed under **GPL-2.0-only** (see
[LICENSE](LICENSE)).

## Component Origins

| Path | Origin | License |
| :--- | :--- | :--- |
| Kernel base (external, fetched at build time) | [`sm7125-mainline/linux`](https://github.com/sm7125-mainline/linux), branch `sm7125-7.4.0-next-20261113`, commit `b609c8409` | GPL-2.0 (upstream copyrights retained) |
| `mainline/patches/0002`–`0005`, `0007`–`0014`, `0016`–`0019` | Authored for this project (see `From:` / `Signed-off-by:` in each patch and [UPSTREAMING.md](UPSTREAMING.md)) | GPL-2.0-only |
| `mainline/patches/0015-wifi-ath10k-set-pmf-peer-flag-on-wcn3990.patch` | Backport of Shunsuke Nagashima's upstream `ath-next` fix (`Fixes: 90eceb3b5fb0`) | GPL-2.0 (original authorship preserved) |
| `mainline/modules/pm6150_chgr_minimal/` | Vendored from [`asidko/pm6150-charger-mainline`](https://github.com/asidko/pm6150-charger-mainline) v0.4 (`alex / joyeuse mainline`), with RMX3081 `fv_mv` and `term_capacity` extensions | GPL-2.0 (see subdirectory `LICENSE`) |
| `mainline/modules/rmx3081_battery_status/` | Original RMX3081 fuel gauge / UPower shim (inspired by `joyeuse_battery_shim` concept) | GPL-2.0-only (see subdirectory `LICENSE`) |
| `build/avbtool.py` | Vendored from Android Open Source Project (`external/avb`) | MIT (see copyright notice inside file) |
| `build/mkbootimg.py`, `build/generate_testkey.sh` | Written for this project | GPL-2.0-only |
| `mainline/dts/`, `mainline/configs/`, `mainline/*.sh`, `mainline/Dockerfile`, `systemd/`, `configs/`, `tools/`, `tests/` | Written for this project | GPL-2.0-only |
| Device firmware (`a615_zap.*`, `a630_*`, `adsp.*`, `modem.*`, `venus.*`, `crbtfw*`, `crnv*`, `bdwlan.bin`, `aw88261_acf.bin`) | Qualcomm / Realme / Awinic / WCN | **Not redistributed** — extracted from your own device via `tools/extract-firmware.sh` or read-only from `/mnt/modem` & `/mnt/bt` at boot |

## Acknowledgements

- **[`sm7125-mainline`](https://github.com/sm7125-mainline/linux)** — upstream SM7125 mainline kernel base.
- **Birk Skyum** — `hci_qca` WCN3990 IBS power-off reset fix (former `0006`, merged upstream in Linux `7.4`).
- **Shunsuke Nagashima** — `ath10k` WCN3990 PMF peer-flag fix backported in `0015`.
- **Kamal Wadhwa / Konrad Dybcio** — upstream `qcom-pm8008` regulator-only patch series (`v11 7/8`).
- **Val Packett / Marc Lainez** — upstream `qcom_qg` patch series.
- **[`asidko/pm6150-charger-mainline`](https://github.com/asidko/pm6150-charger-mainline)** — legacy `pm6150_chgr_minimal` v0.4.
- **Android Open Source Project (Google)** — `build/avbtool.py`.

## Contribution & Attribution Rules

- Do not commit proprietary firmware, NVRAM/calibration partitions, partition dumps, signing keys, or private credentials.
- Preserve original `From:` and `Signed-off-by:` tags per the Linux [Developer Certificate of Origin (DCO)](https://developercertificate.org/).
- Keep third-party license headers intact in vendored files (`build/avbtool.py`, `mainline/modules/pm6150_chgr_minimal/`).

## Disclaimer

This is an independent community port. Flashing custom boot images can cause
data loss or render a device unbootable; always keep a verified backup of your
stock `boot` partition. Not affiliated with or endorsed by Realme, OPPO,
Qualcomm, or Google.

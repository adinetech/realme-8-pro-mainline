# Realme 8 Pro (`RMX3081` / `SM7125`) — Mainline Linux `6.14.7` Port

Mainline Linux `6.14.7-sm7125+` bring-up on **Realme 8 Pro** (`RMX3081`, Snapdragon 720G / `SM7125`, direct `ABL` AVB boot, postmarketOS/Alpine Sway rootfs on microSD with UFS fallback).

## 1. Hardware Status (`#64`)

| Subsystem | Status | Details |
| :--- | :--- | :--- |
| **Boot / SoC / UFS** | Working | Direct `ABL` AVB boot (`testkey_rsa2048.pem` + 15-slot DTB + `abl_compat_stubs.dtsi`), `/dev/sda*` UFS |
| **OLED Display (`1080×2400`)** | Working | `panel-samsung-ams643xy01` + `msm_dpu` + hardware backlight (`ae94000.dsi.0`, `0..2047`) |
| **3D GPU (`Adreno 618`)** | Working | Freedreno `FD618` OpenGL 4.6 / GLES 3.2 (`Mesa 26.1.6`) + `kmscube` via `SECVID_TRUST_CNTL` quirk |
| **Desktop / Input** | Working | Sway (`pixman`) + Waybar + `wvkbd-mobintl` + `ft5x06` touch + `udevd` |
| **Hardware Keys** | Working | Power (`pm8941_pwrkey` OLED toggle), Vol Up (`pm8941_resin`), Vol Down (`gpio-keys` `gpio117`) |
| **microSD & Rootfs** | Working | `sdhc_2` UHS-I SDR104 (`/dev/mmcblk2p1` `28.9G` ext4 rootfs, fallback to `/dev/sda6` loop image) |
| **Haptics & Flash LED** | Working | `pm6150_vib` (`pm8xxx_vib_ffmemless`), `pm6150l_flash` (`white:flash`, `white:flash_1`) |
| **Thermals & RTC** | Working | `qcom-tsens` (`thermal_zone0..24`), `pm6150l-thermal`, `pm6150-thermal`, `/dev/rtc0` |
| **USB (`dwc3` + `pm6150_typec`)** | Working | USB RNDIS (`172.16.42.1`) SSH, `pm6150_typec` + `pm6150_vbus`, OTG Host/HID/Storage (`=y`) |
| **Bluetooth** | Working | `wcn399x` (`hci0` + `bluetoothd` + `CONFIG_BT_BNEP=y`) |
| **Battery** | Partial | `qcom_qg` fuel gauge works; `PM6150` uses SMB5 (no mainline `6.14.7` charger driver) |
| **Wi-Fi (`WCN3990`)** | Blocked | `ath10k_snoc` binds, `rmtfs_mem` `SMC 0x42000c16` (`HLOS+MSS_MSA`) deadlocks `QHEE` (`EL2`) |
| **Audio (`ADSP` / `LPASS`)** | Blocked | QDSP6/SoundWire/`wcd937x` wired, `adsp.mdt` (`pas_id=1`) rejected by `TZ` (`0xffcfffbb` / `-22`) |

## 2. Clean Patch Series (`patches/`)

Based on `sm7125-mainline/linux` (`linux-6.14.7`, commit `d7ab6144b`):
1. `patches/0001-drm-panel-add-samsung-ams643xy01.patch` — Samsung `AMS643XY01` OLED panel driver
2. `patches/0002-arm64-dts-qcom-add-realme-rmx3081.patch` — `sm7125-realme-rmx3081.dts` + `abl_compat_stubs.dtsi`
3. `patches/0003-drm-msm-adreno-skip-secvid-trust-cntl-when-zap-unavailable.patch` — `a6xx_gpu.c` `SECVID_TRUST_CNTL` quirk

## 3. `QHEE` (`0x42000c16`) & `TZ` (`0xffcfffbb`) Findings for RFC

* `pas_id=4` (`modem`) and `pas_id=15` (`ipa_fws`) pass `qcom_scm_pas_init_image()`, whereas `pas_id=1` (`adsp`) and `pas_id=13` (`a615_zap`) fail with `a0=0xffcfffbb` (`-22`) — matching `pmaports#3852` (`realme-rmx1851`).
* `SMC 0x42000c16` (`QCOM_SCM_MP_ASSIGN`) returns `a0=-2, a1=0x56` for `HLOS -> HLOS` and deadlocks `EL2` for `HLOS -> {HLOS, MSS_MSA}` even with:
  * Cached `kzalloc(GFP_KERNEL | GFP_DMA)` + `dcache_clean_inval_poc()` (`virt_to_phys`),
  * Both `0xed600000` (`0x202000`), `0xed800000` (`0x200000`), and `4.14.180`-matched `4 MB`-aligned `2 MB` CMA (`0xffc00000`),
  * `remoteproc0` (`modem`) both `offline` and `running`.
* Exact `#60` `pr_emerg()` dump right before `__qcom_scm_assign_mem()`:
  ```
  qcom_scm_assign_mem: a0=0x00000000a3000040 a1=16 a2=0x00000000a3000000 a3=4 a4=0x00000000a3000080 a5=48 a6=0 mem=[0xed800000,0x200000] src0=0x3 dst0=[3,6]
  ```

## 4. Build & Flash

```sh
# Generate a local test-only AVB signing key once (ignored by Git)
./build/generate_testkey.sh

docker run --rm -v "$PWD:/work" -v rmx3081_mainline_src:/src -w /work rmx3081-mainline-builder bash /work/mainline/build_layer2.sh
python3 build/avbtool.py add_hash_footer --image out/mainline-layer3-boot.img --partition_name boot --partition_size 67108864 --key build/testkey_rsa2048.pem --algorithm SHA256_RSA2048
```

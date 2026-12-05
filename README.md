# Realme 8 Pro (`RMX3081` / `SM7125`) — Mainline Linux `6.14.7`

Public working tree for the mainline Linux bring-up on the Realme 8 Pro
(`RMX3081`, Snapdragon 720G / `SM7125`).

- Repository: <https://github.com/adinetech/realme-8-pro-mainline>
- Kernel base: `sm7125-mainline/linux` (`linux-6.14.7`, commit `d7ab6144b`)
- Boot chain: direct ABL/AVB boot with a test-signed boot image
- Userspace: postmarketOS/Alpine with Sway on microSD, with UFS fallback

## Hardware status

The known-good rollback baseline is checkpoint `#64`
(`backups/mainline-6.14.7-layer3-usbhid.img`, SHA-256
`6b0c3eaf7e5ed8033505e2bbd28b8cf3942e99e86ec766ae8e4e74f04df33eaa`).
The previous golden images are
`backups/mainline-6.14.7-layer4-charger.img` (SHA-256
`e1ccf48b7e71e9101ca96b2c4d5fce0d1739746d115951ff1532741fa5c7f784`),
`backups/mainline-6.14.7-layer5-upower.img` (SHA-256
`7f3b9da59db94dd6d4b643d2141eed6e82710b26d6306d852f300cc2bdb3cc56`),
`backups/mainline-6.14.7-layer6-bt.img` (SHA-256
`de52c94d2e1e062f1a4a1d9886582849d6d1913d982ad01d3edbfd7f2919a606`), and
the probe-only `backups/mainline-6.14.7-layer7-cam-hi846.img` (SHA-256
`5cd1b94d95160b14b4b5d28b8ebfcbfccdfb5c6d7960045e52f3feb49f472279`).
All five earlier golden images must remain untouched. The current golden image
is `backups/mainline-6.14.7-layer7b-cam-hi846-capture.img` (SHA-256
`76dbc8a75cbde7c618e1f728eabf04845e0b63fa35e474731a863f9a54934877`),
which captures real `1632x1224` packed 10-bit RAW frames from the HI846
ultrawide sensor while preserving Layer 6 Bluetooth, charging and UPower
support.

| Subsystem | Status | Notes |
| :--- | :--- | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot and UFS storage |
| OLED display | Working | Samsung `AMS643XY01`, `1080x2400`, DPU and hardware backlight |
| GPU | Working | Adreno 618 with Freedreno; `SECVID_TRUST_CNTL` quirk |
| Desktop / input | Working | Sway, Waybar, on-screen keyboard, touch and hardware keys |
| USB / Type-C | Working | RNDIS/SSH, dual-role 5 V Type-C sink, OTG host, HID and mass storage |
| Bluetooth | Working (Layer 6 image) | `wcn399x`, `hci0`, `bluetoothd`; stable placeholder locally administered public BD_ADDR `02:00:00:00:00:01` |
| Ultrawide camera | Working (Layer 8 image) | `HI846` at `0x0846` on PM8008/CCI0/CAMSS/CSIPHY1; 4-lane `288 MHz` `3264x2448` and `1632x1224` packed 10-bit RAW capture to `/dev/video0` verified |
| Storage | Working | UFS and microSD |
| Haptics / flash LED | Working | `pm6150_vib`, `pm6150l_flash` |
| RGB status LED | Working | PM6150L `rgb:status` on LPG channels 1/2/3 |
| Thermals / RTC | Working | `qcom-tsens`, PMIC thermal zones, PM6150L ADC battery thermistor, `/dev/rtc0` |
| Battery / charging | Working (Layer 5 image) | `qcom_qg` telemetry plus `rmx3081_battery` UPower status; SMB5 charging auto-starts from the initramfs at 1.8 A ICL / 2 A FCC with software JEITA |
| Wi-Fi | Blocked | `ath10k_snoc` binds, but the `QCOM_SCM_MP_ASSIGN` path hangs in QHEE |
| Audio | Blocked | ADSP/GPU-zap authentication returns `0xffcfffbb` (`-22`) |
| Cellular | Partial | Modem remoteproc boots; EFS/data setup is blocked by secure-memory assignment |
| Other cameras / IIO sensors | Not started | The other camera sensors are not wired or enabled |

### Battery charging

Battery charging uses the out-of-tree `pm6150_chgr_minimal` driver from
[asidko/pm6150-charger-mainline](https://github.com/asidko/pm6150-charger-mainline)
(GPL-2.0). The unmodified v0.4 source is vendored in
`mainline/modules/pm6150_chgr_minimal/` with its upstream license and author
credit; `mainline/build_layer2.sh` builds it out-of-tree and packs it into the
boot initramfs.

The Layer 4 image starts charging automatically: `/init` loads the module with
`enable_writes=1 reassert_period_ms=1000 term_capacity=100` before USB and
userspace startup. On the RMX3081, the default limits (`icl_ma=1800`,
`fcc_ma=2000`) produced `FULLON_CHARGE` with stable SMB5 registers and no
OV/UV or `dmesg` faults. The layer was verified across a real reboot: the
module was already loaded, `BAT_CHG_STATUS_1` was `0x03`, `qcom_qg` reported
36.0 °C and about 0.43–0.47 A charging current, and both `rgb:status` and the
5 V Type-C sink were active. See [MAINLINE.md](MAINLINE.md) for the full
register-level checkpoint.

### UPower battery status

The Layer 5 image adds `rmx3081_battery_status`, a status-only implementation
of the upstream shim concept. It forwards real `qcom_qg` voltage, capacity,
temperature, and charge-full values without a Joyeuse OCV curve or capacity
filter, normalizes current to the kernel convention, and derives `STATUS`
from Type-C input presence and actual current with hysteresis. A small
`qcom_qg` patch marks the raw gauge as `scope=Device`; UPower 1.91 therefore
presents `rmx3081_battery` as the system battery with `state: charging` and a
positive energy rate instead of incorrectly reporting discharge.

### Bluetooth BD_ADDR

The Layer 6 image uses `local-bd-address` on the `bluetooth` child of
`&uart3` to give the `wcn399x` controller the stable placeholder, locally
administered public BD_ADDR `02:00:00:00:00:01`. The binding stores address
bytes least-significant first, so the DTS literal is
`[01 00 00 00 00 02]`. The existing `qca/crbtfw21.tlv` rampatch and
`qca/crnv21.bin` NVM firmware remain in use; `bluetoothctl list`, `show`,
`power on`, and `scan on` work immediately after boot without manually
assigning a public address.

### Ultrawide camera capture

Layer 7B builds on the PM8008/CCI0/CAMSS/CSIPHY1 bring-up and fixes the HI846
stream-on failure. The sensor still uses MCLK4 at 24 MHz and the zero-based
four-lane mapping `data-lanes = <0 1 2 3>`; no lane or supply change was needed
for capture.

The failure was a return-value bug in `hi846_set_ctrl()`. A successful
`pm_runtime_get_if_in_use()` returns `1`, which remained in the error variable
after a successful VBLANK/exposure write. `__v4l2_ctrl_handler_setup()` treated
that value as an error and aborted stream-on, causing the driver to power the
sensor back down. `mainline/patches/0004-media-i2c-hi846-clear-positive-pm-success.patch`
clears a positive runtime-PM success value in `hi846_write_reg_16()` while
preserving real errors.

With the fix, the HI846 probes as `0x0846`, the CSID0 test generator's
`CSID0 -> VFE0 RDI0` DMA path passes, and the real
`HI846 -> CSIPHY1 -> CSID0 -> VFE0 RDI0 -> /dev/video0` pipeline captures a
non-empty `1632x1224` packed 10-bit RAW frame (`/tmp/frame.raw`, 2,506,752
bytes) after reboot. CSIPHY1's IRQ counter remains zero because mainline masks
CSIPHY interrupts; VFE/CSID IRQs and frame DMA are the useful completion
signals.

Layer 7B preserves all Layer 6 features. After the capture reboot, `hci0`
powers on and starts discovery at `02:00:00:00:00:01`, both charger/status
modules auto-load, `rmx3081_battery` settles at `Charging` with about
`+289 mA`, UPower reports `state: charging` with about `1.29 W`, `rgb:status`
is present, and the Type-C source is online at 5 V.

### Full-resolution 8MP mode

Layer 8 adds `mainline/patches/0005-media-i2c-hi846-add-3264x2448-8mp-mode.patch`
with the downstream 4-lane `3264x2448` register sequence, `frame_len = 2526`
and the full-sensor crop. The sensor endpoint now also advertises
`288000000` Hz alongside `80000000` and `200000000`; the sensor's link-frequency
control reports `288 MHz` in this mode. The VFE0 RDI0 capture format is
`3264x2448` `pGAA`, with `link_frequency=2 (288000000)` verified after reboot.

### Persistent HI846 snapshots

The persistent rootfs keeps `media-ctl`, `v4l2-ctl` and their runtime libraries
in `/usr/local/camtools`, with `/usr/local/bin/rmx3081-cam-snap` (mode `0755`).
The helper configures `HI846 -> CSIPHY1 -> CSID0 -> VFE0 RDI0 -> /dev/video0`
and captures one frame under `timeout -k 3 15`. It supports `--mode 2mp`
(`1632x1224`, exposure `1800`, analogue gain `96`) and `--mode 8mp`
(`3264x2448`, exposure `2200`, analogue gain `128`); 8MP is the default. The
output defaults to `/tmp/frame.raw`, and `RMX3081_EXPOSURE`,
`RMX3081_ANALOGUE_GAIN`, `RMX3081_DIGITAL_GAIN` and `RMX3081_MODE` override the
defaults. A boot hook bind-mounts the persistent `/usr/local` into the
initramfs control shell, so the command works immediately after reboot without
`/tmp` staging.

The native 8MP VFE line stride is 4080 bytes (the active 10-bit data already
meets the driver's alignment), giving a 9,987,840-byte frame.
`tools/hi846_raw2png.py` also accepts the 4096-byte-line 10,027,008-byte variant.
It auto-detects 2MP versus 8MP from file size, unpacks the packed SGBRG10 data,
applies black-level correction (64 DN by default), radial lens-shading
compensation, gray-world or daylight white balance, a 3x3 sRGB CCM, soft
highlight rolloff, sRGB gamma and an unsharp mask, then reports dimensions and
RAW/PNG min, max, mean and non-zero dynamic range:

```sh
python3 tools/hi846_raw2png.py /tmp/rmx3081_hi846.raw /tmp/rmx3081_hi846.png
```

### Recent findings

- Moving `rmtfs_mem` to a Slot-2 address (`0x8ae00000`) did not avoid the
  QHEE hang; CPU3 stopped servicing timer interrupts while the other CPUs
  remained alive.
- The rmtfs userspace daemon needs a reserved-memory node whose name starts
  with `rmtfs`; `rmtfs -P` uses the raw `modemst1`, `modemst2`, `fsc`, and
  `fsg` partitions.
- With those userspace issues addressed, the modem reaches EFS setup but fails
  with `rmts_get_buffer api failed`. The shared buffer still needs a secure
  memory assignment, so cellular data is not an independent workaround for
  the QHEE blocker.
- `sc7180.dtsi` sets `qcom,msa-fixed-perm`, so ath10k skips its own MSA
  assignment on this platform.

## Repository layout

- `mainline/dts/` — board DTS and ABL compatibility stubs
- `mainline/build_*.sh` — kernel, DTB, initramfs and rootfs build scripts
- `patches/` — clean patch series for the panel, DTS and GPU quirk
- `build/` — build helpers, AVB tooling and local test-key generator
- `MAINLINE.md` — detailed hardware and QHEE notes

Large images, firmware, backups, kernel trees and local analysis notes are
intentionally ignored. They are not part of this repository.

## Build

Prerequisites: Docker/OrbStack and OpenSSL.

Generate a local test-only AVB signing key once:

```sh
./build/generate_testkey.sh
```

Build the kernel, DTB and initramfs:

```sh
docker run --rm -v "$PWD:/work" -v rmx3081_mainline_src:/src -w /work \
  rmx3081-mainline-builder bash /work/mainline/build_layer2.sh
```

Sign a locally built boot image:

```sh
python3 build/avbtool.py add_hash_footer \
  --image out/mainline-layer3-boot.img \
  --partition_name boot \
  --partition_size 67108864 \
  --key build/testkey_rsa2048.pem \
  --algorithm SHA256_RSA2048
```

The generated key is local and ignored by Git. It is for development only;
do not use it for production signing.

## Flashing

Keep a known-good boot image and verify its checksum before flashing anything.
Boot images and device backups are intentionally not distributed here.

## Related public repository

- [realme-8-pro-docker-kernel](https://github.com/adinetech/realme-8-pro-docker-kernel)
  — Android/Docker kernel workspace and runtime notes.

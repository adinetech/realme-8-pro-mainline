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
`7f3b9da59db94dd6d4b643d2141eed6e82710b26d6306d852f300cc2bdb3cc56`), and
`backups/mainline-6.14.7-layer6-bt.img` (SHA-256
`de52c94d2e1e062f1a4a1d9886582849d6d1913d982ad01d3edbfd7f2919a606`).
The `#64`, Layer 4, Layer 5 and Layer 6 images must remain untouched. The
current golden image is `backups/mainline-6.14.7-layer7-cam-hi846.img`
(SHA-256
`5cd1b94d95160b14b4b5d28b8ebfcbfccdfb5c6d7960045e52f3feb49f472279`),
which brings up PM8008 camera power, CCI0, CAMSS/CSIPHY1 and the HI846
ultrawide sensor while preserving the Layer 6 Bluetooth, charging and UPower
support.

| Subsystem | Status | Notes |
| :--- | :--- | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot and UFS storage |
| OLED display | Working | Samsung `AMS643XY01`, `1080x2400`, DPU and hardware backlight |
| GPU | Working | Adreno 618 with Freedreno; `SECVID_TRUST_CNTL` quirk |
| Desktop / input | Working | Sway, Waybar, on-screen keyboard, touch and hardware keys |
| USB / Type-C | Working | RNDIS/SSH, dual-role 5 V Type-C sink, OTG host, HID and mass storage |
| Bluetooth | Working (Layer 6 image) | `wcn399x`, `hci0`, `bluetoothd`; stable placeholder locally administered public BD_ADDR `02:00:00:00:00:01` |
| Ultrawide camera | Probe working (Layer 7 image) | `HI846` at `0x0846` on CCI0/CAMSS/CSIPHY1; `media-ctl` topology active, CSI-2 frame DMA capture next |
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

### Ultrawide camera bring-up

Layer 7 enables the PM8008 camera regulators, CCI0 master 1, CAMSS/CSIPHY1 and
the Hynix HI846 8 MP ultrawide sensor at 7-bit address `0x22`. The sensor uses
MCLK4 at 24 MHz and the zero-based four-lane CSI-2 mapping
`data-lanes = <0 1 2 3>`. The PM8008 driver runs in regulator-only mode
because its interrupt output is not connected on this board.

The clean Layer 7 image probes `hi846 13-0022` with chip ID `0x0846` and
`using 4 mipi lanes`. `media-ctl` exposes the active pipeline
`HI846 -> CSIPHY1 -> CSID0 -> VFE0 RDI0 -> /dev/video0`. Sensor, CSID and VFE
formats can be configured through V4L2. CSI-2 frame DMA capture is the next
step: the raw stream still times out with an empty capture file, so no camera
frame is claimed as verified yet.

Layer 7 keeps the Layer 6 Bluetooth address and firmware setup. Across a real
reboot, `hci0` powers on and starts discovery, both charger/status modules
auto-load, `rmx3081_battery` reports `Charging` with a positive battery
current, UPower reports charging, `rgb:status` is present, and the Type-C
source is online at 5 V.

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

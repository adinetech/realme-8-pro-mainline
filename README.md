# Realme 8 Pro (`RMX3081` / `SM7125`) — Mainline Linux `6.14.7`

Public working tree for the mainline Linux bring-up on the Realme 8 Pro
(`RMX3081`, Snapdragon 720G / `SM7125`).

- Repository: <https://github.com/adinetech/realme-8-pro-mainline>
- Kernel base: `sm7125-mainline/linux` (`linux-6.14.7`, commit `d7ab6144b`)
- Boot chain: direct ABL/AVB boot with a test-signed boot image
- Userspace: postmarketOS/Alpine with Sway on microSD, with UFS fallback

## Hardware status

The known-good rollback baseline is checkpoint `#64`.

| Subsystem | Status | Notes |
| :--- | :--- | :--- |
| Boot / SoC / UFS | Working | Direct ABL/AVB boot and UFS storage |
| OLED display | Working | Samsung `AMS643XY01`, `1080x2400`, DPU and hardware backlight |
| GPU | Working | Adreno 618 with Freedreno; `SECVID_TRUST_CNTL` quirk |
| Desktop / input | Working | Sway, Waybar, on-screen keyboard, touch and hardware keys |
| USB | Working | RNDIS/SSH, Type-C, OTG host, HID and mass storage |
| Bluetooth | Working | `wcn399x`, `hci0`, `bluetoothd` |
| Storage | Working | UFS and microSD |
| Haptics / flash LED | Working | `pm6150_vib`, `pm6150l_flash` |
| Thermals / RTC | Working | `qcom-tsens`, PMIC thermal zones, `/dev/rtc0` |
| Battery | Partial | Fuel gauge works; SMB5 charging is not supported |
| Wi-Fi | Blocked | `ath10k_snoc` binds, but the `QCOM_SCM_MP_ASSIGN` path hangs in QHEE |
| Audio | Blocked | ADSP/GPU-zap authentication returns `0xffcfffbb` (`-22`) |
| Cellular | Partial | Modem remoteproc boots; EFS/data setup is blocked by secure-memory assignment |
| Cameras / IIO sensors | Not started | Not wired or enabled |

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

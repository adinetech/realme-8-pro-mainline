# Security & Trust Model

## Never Commit

| Class | Examples |
| :--- | :--- |
| Credentials & keys | Wi-Fi passphrases, NetworkManager connection profiles, SSH private keys, AVB signing keys (`*.pem`, `*.key`), `.env` files |
| Device-unique data | Partition dumps (`persist`, `modemst*`, `fsg`, `ocdt`), IMEI, serial numbers, peer Bluetooth/Wi-Fi MAC addresses |
| Proprietary blobs | Firmware (`*.mbn`, `*.mdt`, `*.b00`–`*.b99`, `*.bin`), boot images (`*.img`), compiled kernel modules (`*.ko`) |
| Local notes | `HANDOFF.md`, `HANDOVER.md`, `*_HANDOFF.md`, agent config directories |

`.gitignore` excludes these patterns and `./tools/check-repo.sh` scans tracked
files for accidental private keys and tokens. Before pushing manually, verify:

```sh
git ls-files | grep -E '\.(img|ko|pem|key|mbn|mdt|bin|tar\.gz)$'   # must print nothing
```

## Security Properties of Running This Port

Please be aware of these deliberate bring-up trade-offs:

1. **Emergency rescue SSH shell is unauthenticated:**
   If the initramfs fails to mount a rootfs, `mainline/build_boot.sh` starts
   `dropbear -B -E -R -p 22` over USB RNDIS (`172.16.42.1/24`) with an empty
   root password (`root::0:...` in `/etc/shadow`) so a host connected over USB
   can recover the device. Do not leave an unbootable device plugged into an
   untrusted USB host.
2. **Default Ubuntu rootfs credentials:**
   `mainline/build_rootfs_ubuntu.sh` sets
   `ROOT_PASSWORD="${ROOT_PASSWORD:-rmx3081}"` and enables `PermitRootLogin yes`
   in `/etc/ssh/sshd_config.d/10-rmx3081.conf` for initial USB RNDIS access.
   Override `ROOT_PASSWORD` at build time or run `passwd` and switch to SSH
   keys immediately on first boot.
3. **Unlocked bootloader & local AVB test key:**
   `build/generate_testkey.sh` generates a local, uncommitted RSA-2048 test key
   solely to satisfy Realme ABL's AVB footer requirement. An unlocked bootloader
   accepts any signing key and provides **no verified-boot tamper protection**.
4. **Unencrypted rootfs:**
   Neither the microSD rootfs nor the internal UFS `userdata` / `ubuntu` ext4
   partition is encrypted by default. Anyone with physical access (or fastboot
   access) can read or modify the filesystem.
5. **Charging & reverse-OTG daemons run as `root`:**
   `rmx3081-pps-chg`, `rmx3081-vooc-chg`, and `rmx3081-rev-guard` hold hardware
   protection limits (SC8541 `BATOVP`/`VBUS_OVP`/`VAC_OVP`/`BUSOCP`/`TDIE_OTP`
   and 5 s hardware watchdog) and restore safe defaults on exit/fault. On
   legacy kernels without `sc8541-charger` (`0019`), they fall back to raw
   `I2C_SLAVE_FORCE` writes to `/dev/i2c-5` (`0x65`). Do not disable hardware
   protections or raise voltage/current caps beyond rated cell limits.

## Reporting Vulnerabilities

For regular bugs, open a GitHub issue. For security-sensitive findings, email
**`hello@adinetech.com`** or use GitHub's private vulnerability reporting on
this repository.

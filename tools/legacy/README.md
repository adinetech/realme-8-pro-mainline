# Legacy Layer 7–9 Helpers (`tools/legacy/`)

These scripts were built for the earlier **Alpine / Sway / Phosh chroot** bring-up
stages (Layers 7–9) before migrating to native **Ubuntu Server `24.04` (`systemd`
PID 1)** with `NetworkManager` and `systemd-logind`.

They are kept for reference and Alpine/Phosh fallback builds; for the standard
Layer 14 Ubuntu setup, use [`tools/install.sh`](../install.sh) instead.

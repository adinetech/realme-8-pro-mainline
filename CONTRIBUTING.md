# Contributing

Thanks for helping improve mainline Linux support for the **Realme 8 Pro (`RMX3081` / `SM7125`)**.

This repository is a **porting and build workspace**, not a fork of `torvalds/linux`. For sending patches directly to the upstream Linux kernel, see [UPSTREAMING.md](UPSTREAMING.md).

## Ground Rules

- **Never commit secrets or device-specific private data:** no Wi-Fi credentials, SSH keys, signing keys (`*.pem`, `*.key`), router MAC addresses, Bluetooth peer addresses, raw partition dumps, firmware blobs, or local handoff notes (`HANDOFF.md`, `HANDOVER.md`).
- **Keep patches scoped and attributed:** one logical change per patch. Never invent placeholder group names in `Signed-off-by:` for upstream submissions — use your real name and email per the Linux [Developer Certificate of Origin (DCO)](https://developercertificate.org/).
- **Preserve golden-image history and rollback safety:** document exact verification steps (commands run, hardware behavior observed, boot/reboot results) when touching DTS, kernel patches, or out-of-tree modules.

## Before Opening a PR

Run the repository verification suite:

```sh
./tools/check-repo.sh
```

This checks:
1. Shell script syntax (`bash -n`) and static analysis (`shellcheck -S warning`).
2. Python syntax (`py_compile`), including extensionless Python helpers.
3. Patch directory visibility and basic header checks.
4. Basic hygiene scan for accidentally committed credentials or local paths.

## Coding Style

See [`.editorconfig`](.editorconfig) for indentation and line-ending conventions:
- **C, DTS, Makefiles:** tabs (width 8), matching Linux kernel style.
- **Shell scripts:** `bash` or POSIX `sh` with `set -euo pipefail` where appropriate; keep `shellcheck -S warning` clean.
- **Python:** 4 spaces, standard library only unless explicitly noted.
- **Docs:** concise GitHub-Flavored Markdown; keep hardware status claims backed by live tests.

## Commit Messages

Follow concise, descriptive subjects matching existing history:
- `dts: ...` — device tree changes under `mainline/dts/`
- `patches: ...` — kernel patches under `mainline/patches/`
- `modules: ...` — out-of-tree modules under `mainline/modules/`
- `tools: ...` — runtime scripts, udev rules, and helpers under `tools/`
- `docs: ...` — documentation updates
- `ci: ...` — verification script or GitHub Actions workflow changes

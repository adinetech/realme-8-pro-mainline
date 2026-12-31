## Summary

<!-- Describe what this PR changes and why. -->

## Scope

- [ ] `dts:` (`mainline/dts/`)
- [ ] `patches:` (`mainline/patches/`)
- [ ] `modules:` (`mainline/modules/`)
- [ ] `tools:` / `systemd:` / `configs:`
- [ ] `docs:` / `ci:` / `tests:`

## Verification

- [ ] `./tools/check-repo.sh` passes locally
- [ ] Unit tests (`pytest` / `python3 -m unittest`) pass
- [ ] Hardware test notes attached (commands run, observed behavior, reboot check — required for DTS/patch/daemon changes)

## Hygiene & DCO Checklist

- [ ] No firmware blobs, signing keys, partition dumps, credentials, MAC addresses, or local handoff notes included
- [ ] Kernel patches carry real `From:` and `Signed-off-by:` tags per the [DCO](https://developercertificate.org/) (`diff --git` format)
- [ ] Original authorship preserved for any backports or third-party code
- [ ] Docs updated if user-facing behavior, patch numbering, or hardware status changed

#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

fail=0

echo "==> Checking shell script syntax"
SHELL_FILES=(
  build/*.sh
  mainline/*.sh
  tools/*.sh
  tools/rmx3081-audio-systemd
  tools/rmx3081-batt-guard
  tools/rmx3081-cam-snap
  tools/rmx3081-pan-up
  tools/rmx3081-sysinit
  tools/rmx3081-zram
  tools/legacy/*.sh
  tools/legacy/rmx3081-cam-boot-hook
  tools/legacy/rmx3081-iw
  tools/legacy/rmx3081-wifi-up
  tools/legacy/rmx3081-wifi-watch
  tools/legacy/rmx3081-wpa_supplicant
  tools/legacy/udhcpc-default.script
)
for f in "${SHELL_FILES[@]}"; do
  [ -f "$f" ] || continue
  if ! bash -n "$f"; then
    echo "FAIL: syntax error in $f"
    fail=1
  fi
done

echo "==> Running shellcheck (-S warning)"
if command -v shellcheck >/dev/null 2>&1; then
  if ! shellcheck -S warning "${SHELL_FILES[@]}"; then
    fail=1
  fi
else
  echo "WARN: shellcheck not installed; skipping"
fi

echo "==> Checking Python syntax"
PY_FILES=(
  build/avbtool.py
  build/mkbootimg.py
  tests/*.py
  tools/hi846_raw2png.py
  tools/rmx3081-ntp-sync
  tools/rmx3081-oled-dash
  tools/rmx3081-pps-chg
  tools/rmx3081-pps-ctl
  tools/rmx3081-vooc-chg
  tools/rmx3081-vooc-ctl
  tools/rmx3081-chg-log
  tools/rmx3081-pwrbtn-blank
  tools/rmx3081-rev-ctl
  tools/rmx3081-rev-guard
  tools/legacy/rmx3081-login1-backlight
)
for f in "${PY_FILES[@]}"; do
  [ -f "$f" ] || continue
  if ! python3 -B -c "import py_compile; py_compile.compile('$f', doraise=True)"; then
    echo "FAIL: Python syntax error in $f"
    fail=1
  fi
done

echo "==> Validating JSON configs and systemd service units"
if ! python3 -B - << 'EOF'
import configparser, glob, json, os, shlex, sys

err = 0
for jf in sorted(glob.glob("configs/**/*.json", recursive=True)):
    try:
        with open(jf, encoding="utf-8") as fh:
            json.load(fh)
    except Exception as e:
        print(f"FAIL: invalid JSON in {jf}: {e}")
        err = 1

for uf in sorted(glob.glob("systemd/*.service")):
    cp = configparser.ConfigParser(interpolation=None)
    try:
        cp.read(uf, encoding="utf-8")
    except Exception as e:
        print(f"FAIL: invalid systemd unit {uf}: {e}")
        err = 1
        continue
    for sec in ("Unit", "Service", "Install"):
        if sec not in cp:
            print(f"FAIL: {uf} missing [{sec}] section")
            err = 1
    exec_start = cp.get("Service", "ExecStart", fallback="").strip()
    if not exec_start:
        print(f"FAIL: {uf} missing ExecStart")
        err = 1
        continue
    tokens = shlex.split(exec_start)
    # Locate the /usr/local/bin/<tool> target and ensure it exists in tools/
    target = next((t for t in tokens if t.startswith("/usr/local/bin/")), None)
    if target:
        tool_name = os.path.basename(target)
        if not os.path.isfile(os.path.join("tools", tool_name)):
            print(f"FAIL: {uf} references {target} which is missing from tools/")
            err = 1
sys.exit(err)
EOF
then
  fail=1
fi

echo "==> Checking relative Markdown links and trailing newlines"
if ! python3 -B - << 'EOF'
import os, re, subprocess, sys

files = subprocess.check_output(["git", "ls-files"], text=True).splitlines()
err = 0
for f in files:
    if not os.path.exists(f):
        continue
    if f.endswith(".md"):
        text = re.sub(r"```.*?```", "", open(f, encoding="utf-8").read(), flags=re.S)
        for m in re.finditer(r"\[[^\]]+\]\(([^)#]+)(?:#[^)]+)?\)", text):
            target = m.group(1).strip()
            if target.startswith(("http://", "https://", "mailto:")):
                continue
            resolved = os.path.normpath(os.path.join(os.path.dirname(f), target))
            if not os.path.exists(resolved):
                print(f"FAIL: broken link in {f}: ({target}) -> {resolved}")
                err = 1
    if not f.endswith(".patch"):
        raw = open(f, "rb").read()
        if b"\r\n" in raw:
            print(f"FAIL: CRLF line endings in {f}")
            err = 1
        if raw and not raw.endswith(b"\n"):
            print(f"FAIL: missing trailing newline in {f}")
            err = 1
sys.exit(err)
EOF
then
  fail=1
fi

echo "==> Auditing patch headers (From, Subject, Signed-off-by, diff --git)"
for p in mainline/patches/*.patch; do
  [ -f "$p" ] || continue
  has_from=$(grep -c '^From:' "$p" || true)
  has_subj=$(grep -c '^Subject:' "$p" || true)
  has_sob=$(grep -c '^Signed-off-by:' "$p" || true)
  has_gitdiff=$(grep -c '^diff --git ' "$p" || true)
  if [ "$has_from" -eq 0 ] || [ "$has_subj" -eq 0 ] || [ "$has_sob" -eq 0 ] || [ "$has_gitdiff" -eq 0 ]; then
    echo "FAIL: $p missing header field (From=$has_from Subject=$has_subj SoB=$has_sob diff_git=$has_gitdiff)"
    fail=1
  fi
done

echo "==> Checking for accidental private keys / credentials"
if git grep -nE 'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}' -- ':!tools/check-repo.sh' >/dev/null 2>&1; then
  echo "FAIL: possible secret/private key detected!"
  git grep -nE 'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}' -- ':!tools/check-repo.sh'
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "==> Repository checks FAILED"
  exit 1
fi
echo "==> All repository checks PASSED"

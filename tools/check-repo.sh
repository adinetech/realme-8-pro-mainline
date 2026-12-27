#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

fail=0

echo "==> Checking shell script syntax"
SHELL_FILES=(
  build/*.sh
  mainline/*.sh
  tools/*.sh
  tools/rmx3081-batt-guard
  tools/rmx3081-cam-boot-hook
  tools/rmx3081-cam-snap
  tools/rmx3081-iw
  tools/rmx3081-pan-up
  tools/rmx3081-wifi-up
  tools/rmx3081-wifi-watch
  tools/rmx3081-wpa_supplicant
  tools/udhcpc-default.script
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
  tools/hi846_raw2png.py
  tools/rmx3081-login1-backlight
)
for f in "${PY_FILES[@]}"; do
  [ -f "$f" ] || continue
  if ! python3 -B -c "import py_compile; py_compile.compile('$f', doraise=True)"; then
    echo "FAIL: Python syntax error in $f"
    fail=1
  fi
done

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

echo "==> Auditing patch headers (informational)"
for p in mainline/patches/*.patch; do
  [ -f "$p" ] || continue
  has_from=$(grep -c '^From:' "$p" || true)
  has_subj=$(grep -c '^Subject:' "$p" || true)
  has_sob=$(grep -c '^Signed-off-by:' "$p" || true)
  if [ "$has_from" -eq 0 ] || [ "$has_subj" -eq 0 ] || [ "$has_sob" -eq 0 ]; then
    echo "NOTE: $p missing From/Subject/Signed-off-by (From=$has_from Subject=$has_subj SoB=$has_sob)"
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

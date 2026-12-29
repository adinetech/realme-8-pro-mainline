#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# One-command installer for RMX3081 mainline Linux userspace tools, configs,
# udev rules, and systemd services.
#
# Run directly on the phone (as root) or against an offline mounted rootfs:
#   sudo ./tools/install.sh
#   sudo ./tools/install.sh --with-oled --with-docker
#   sudo ./tools/install.sh --root /mnt/rootfs --no-enable
#   sudo ./tools/install.sh --uninstall
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOT=""
WITH_OLED=0
WITH_DOCKER=0
ENABLE_SERVICES=1
DRY_RUN=0
UNINSTALL=0

usage() {
    cat <<'EOF'
Usage: install.sh [OPTIONS]

Install RMX3081 mainline userspace daemons, CLI helpers, system configs, and
systemd services on Ubuntu/Debian-based aarch64 rootfs.

Options:
  --with-oled       Also install and enable rmx3081-oled-dash (requires python3-pil)
  --with-docker     Install Docker daemon drop-in (DOCKER_INSECURE_NO_IPTABLES_RAW=1)
                    and switch iptables/ip6tables to legacy mode when present
  --root <dir>      Install into an offline mounted rootfs directory (implies --no-start)
  --no-enable       Install unit files without enabling/starting systemd services
  --dry-run         Show actions without modifying the filesystem
  --uninstall       Remove installed binaries, unit files, and drop-in configs
  -h, --help        Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --with-oled)   WITH_OLED=1 ;;
        --with-docker) WITH_DOCKER=1 ;;
        --root)
            [ "$#" -ge 2 ] || { echo "ERROR: --root requires a path" >&2; exit 2; }
            ROOT="$2"
            shift
            ;;
        --no-enable)   ENABLE_SERVICES=0 ;;
        --dry-run)     DRY_RUN=1 ;;
        --uninstall)   UNINSTALL=1 ;;
        -h|--help)     usage; exit 0 ;;
        *)             echo "ERROR: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

ROOT="${ROOT%/}"

run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

if [ "$DRY_RUN" -eq 0 ] && [ -z "$ROOT" ] && [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: please run as root (e.g. sudo $0 $*)" >&2
    exit 1
fi

CORE_BINS=(
    rmx3081-sysinit
    rmx3081-audio-systemd
    rmx3081-batt-guard
    rmx3081-pps-chg
    rmx3081-pps-ctl
    rmx3081-vooc-chg
    rmx3081-vooc-ctl
    rmx3081-chg-log
    rmx3081-rev-guard
    rmx3081-rev-ctl
    rmx3081-pwrbtn-blank
    rmx3081-ntp-sync
    rmx3081-cam-snap
    rmx3081-pan-up
)

CORE_SERVICES=(
    rmx3081-mods.service
    rmx3081-audio.service
    rmx3081-batt-guard.service
    rmx3081-pps-chg.service
    rmx3081-vooc-chg.service
    rmx3081-chg-log.service
    rmx3081-rev-guard.service
    rmx3081-pwrbtn.service
    rmx3081-ntp.service
)

if [ "$UNINSTALL" -eq 1 ]; then
    echo "==> Uninstalling RMX3081 userspace tools and systemd services"
    ALL_SERVICES=("${CORE_SERVICES[@]}" rmx3081-oled-dash.service)
    if [ -z "$ROOT" ] && command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        for svc in "${ALL_SERVICES[@]}"; do
            run systemctl disable --now "$svc" 2>/dev/null || true
        done
    fi
    for svc in "${ALL_SERVICES[@]}"; do
        run rm -f "${ROOT}/etc/systemd/system/${svc}"
    done
    for bin in "${CORE_BINS[@]}" rmx3081-oled-dash; do
        run rm -f "${ROOT}/usr/local/bin/${bin}"
    done
    run rm -f \
        "${ROOT}/etc/udev/rules.d/99-rmx3081-usb0.rules" \
        "${ROOT}/etc/NetworkManager/conf.d/99-rmx3081.conf" \
        "${ROOT}/etc/systemd/logind.conf.d/10-rmx3081.conf" \
        "${ROOT}/etc/systemd/system/docker.service.d/10-rmx3081.conf"
    if [ -z "$ROOT" ] && command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        run systemctl daemon-reload
    fi
    echo "==> Uninstall complete (user configs under ${ROOT}/etc/rmx3081/ were preserved)"
    exit 0
fi

echo "==> Installing RMX3081 binaries to ${ROOT}/usr/local/bin"
run install -d -m 0755 "${ROOT}/usr/local/bin"
for bin in "${CORE_BINS[@]}"; do
    run install -m 0755 "${REPO_DIR}/tools/${bin}" "${ROOT}/usr/local/bin/${bin}"
done
if [ "$WITH_OLED" -eq 1 ]; then
    run install -m 0755 "${REPO_DIR}/tools/rmx3081-oled-dash" "${ROOT}/usr/local/bin/rmx3081-oled-dash"
fi

echo "==> Installing system configs (udev, NetworkManager, logind, /etc/rmx3081)"
run install -d -m 0755 \
    "${ROOT}/etc/rmx3081" \
    "${ROOT}/var/lib/rmx3081" \
    "${ROOT}/etc/udev/rules.d" \
    "${ROOT}/etc/NetworkManager/conf.d" \
    "${ROOT}/etc/systemd/logind.conf.d" \
    "${ROOT}/etc/systemd/system"

run install -m 0644 "${REPO_DIR}/configs/udev/99-rmx3081-usb0.rules" \
    "${ROOT}/etc/udev/rules.d/99-rmx3081-usb0.rules"
run install -m 0644 "${REPO_DIR}/configs/NetworkManager/99-rmx3081.conf" \
    "${ROOT}/etc/NetworkManager/conf.d/99-rmx3081.conf"
run install -m 0644 "${REPO_DIR}/configs/logind/10-rmx3081.conf" \
    "${ROOT}/etc/systemd/logind.conf.d/10-rmx3081.conf"

# Preserve existing user-tuned JSON configs if present
for cfg in pps-charge.json vooc-charge.json rev-charge.json; do
    dst="${ROOT}/etc/rmx3081/${cfg}"
    if [ -f "$dst" ]; then
        echo "    keeping existing ${dst}"
    else
        run install -m 0644 "${REPO_DIR}/configs/rmx3081/${cfg}" "$dst"
    fi
done

if [ "$WITH_DOCKER" -eq 1 ]; then
    echo "==> Installing Docker compatibility drop-in"
    run install -d -m 0755 "${ROOT}/etc/systemd/system/docker.service.d"
    run install -m 0644 "${REPO_DIR}/configs/docker/10-rmx3081.conf" \
        "${ROOT}/etc/systemd/system/docker.service.d/10-rmx3081.conf"
    if [ -z "$ROOT" ] && command -v update-alternatives >/dev/null 2>&1; then
        [ -x /usr/sbin/iptables-legacy ] && run update-alternatives --set iptables /usr/sbin/iptables-legacy || true
        [ -x /usr/sbin/ip6tables-legacy ] && run update-alternatives --set ip6tables /usr/sbin/ip6tables-legacy || true
    fi
fi

echo "==> Installing systemd unit files"
SERVICES=("${CORE_SERVICES[@]}")
if [ "$WITH_OLED" -eq 1 ]; then
    SERVICES+=(rmx3081-oled-dash.service)
fi
for svc in "${SERVICES[@]}"; do
    run install -m 0644 "${REPO_DIR}/systemd/${svc}" "${ROOT}/etc/systemd/system/${svc}"
done

if [ "$ENABLE_SERVICES" -eq 1 ]; then
    if [ -n "$ROOT" ]; then
        echo "==> Enabling services offline in ${ROOT}"
        run install -d -m 0755 "${ROOT}/etc/systemd/system/multi-user.target.wants"
        for svc in "${SERVICES[@]}"; do
            run ln -sf "/etc/systemd/system/${svc}" \
                "${ROOT}/etc/systemd/system/multi-user.target.wants/${svc}"
        done
        # Mask binfmt_misc units (CONFIG_BINFMT_MISC is not enabled in kernel)
        run ln -sf /dev/null "${ROOT}/etc/systemd/system/proc-sys-fs-binfmt_misc.mount"
        run ln -sf /dev/null "${ROOT}/etc/systemd/system/systemd-binfmt.service"
    elif command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        echo "==> Reloading systemd and enabling services"
        run systemctl mask proc-sys-fs-binfmt_misc.mount systemd-binfmt.service 2>/dev/null || true
        run systemctl daemon-reload
        for svc in "${SERVICES[@]}"; do
            run systemctl enable "$svc"
        done
        if command -v udevadm >/dev/null 2>&1; then
            run udevadm control --reload-rules || true
        fi
        # Start/restart background daemons safely
        for svc in rmx3081-mods.service rmx3081-audio.service rmx3081-batt-guard.service \
                   rmx3081-pps-chg.service rmx3081-vooc-chg.service rmx3081-chg-log.service \
                   rmx3081-rev-guard.service rmx3081-pwrbtn.service; do
            run systemctl restart "$svc" || true
        done
        if [ "$WITH_OLED" -eq 1 ]; then
            run systemctl restart rmx3081-oled-dash.service || true
        fi
    else
        echo "WARN: systemd is not running; unit files installed without starting."
    fi
fi

echo ""
echo "==> Done! Useful CLI commands:"
echo "    rmx3081-pps-ctl status   # 40-48 W USB-PD PPS direct charge-pump status"
echo "    rmx3081-vooc-ctl status  # Realme SuperVOOC / SuperDart (RT5125 + SC8541) status"
echo "    rmx3081-rev-ctl status   # 15 W reverse USB-C powerbank status"
echo "    rmx3081-cam-snap         # HI846 8MP ultrawide RAW capture"

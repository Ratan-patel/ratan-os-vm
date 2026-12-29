#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
START_ONLY=0
[[ "${1:-}" == "--start-only" ]] && START_ONLY=1

export RATAN_VM_DIR="${RATAN_VM_DIR:-$HOME/.local/share/ratan-vm}"
mkdir -p "${RATAN_VM_DIR}"
chmod 700 "${RATAN_VM_DIR}" 2>/dev/null || true

SUDO=""
if [[ "$(id -u)" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

if [[ "$START_ONLY" -eq 0 ]]; then
  echo "🚀 Ratan OS Cloud VM Setup v2.8.1 (Auto-Sized + Command Center + Hardened Loopback)"
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq --no-install-recommends \
    qemu-system-x86 qemu-utils websockify novnc curl jq tmux ripgrep shellcheck openssl nmap python3 ca-certificates
  $SUDO install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl
  $SUDO install -m 0755 "${ROOT}/bin/vm-cockpit.py" /usr/local/bin/ratan-vm-cockpit
else
  [[ -x /usr/local/bin/vmctl ]] || $SUDO install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl
  [[ -x /usr/local/bin/ratan-vm-cockpit ]] || $SUDO install -m 0755 "${ROOT}/bin/vm-cockpit.py" /usr/local/bin/ratan-vm-cockpit
fi

echo ""
vmctl profile
echo ""
vmctl doctor
echo ""
bash "${ROOT}/.devcontainer/start-desktop.sh"
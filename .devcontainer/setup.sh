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
  echo "🚀 Ratan OS Cloud VM Setup v2.8 (Auto-Sized 4GB/8GB/16GB+ + Hardened Loopback)"
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq --no-install-recommends \
    qemu-system-x86 qemu-utils websockify novnc curl jq tmux ripgrep shellcheck openssl nmap python3 ca-certificates
  $SUDO install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl
elif [[ ! -x /usr/local/bin/vmctl ]]; then
  $SUDO install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl
fi

echo ""
vmctl profile
echo ""
vmctl doctor
echo ""

# Auto-start lightweight Alpine lab if QEMU is installed and no VM is already running.
if command -v qemu-system-x86_64 >/dev/null 2>&1; then
  if ! vmctl status | grep -q "running"; then
    vmctl start alpine || echo "⚠ Auto-boot skipped (run 'vmctl start alpine' or 'vmctl start ratansec' manually)."
  else
    vmctl status
  fi
fi

cat <<'EOF'

==================================================================
✅ Ratan OS Cloud VM READY (All ports loopback + private visibility)
   noVNC Desktop : Ports tab -> 6080 (private)
   RatanSec OS   : vmctl stop && vmctl start ratansec   (port 8000)
   Profile/RAM   : vmctl profile  (4GB->2G, 8GB->3-4G, 16GB+->6-8G)
   Security      : vmctl harden-check | vmctl sandbox on | vmctl isolate on
   Audit / BOM   : vmctl sbom . | vmctl escape-check | vmctl measure
==================================================================
EOF
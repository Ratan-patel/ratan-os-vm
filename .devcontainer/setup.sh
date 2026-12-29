#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
START_ONLY=0
WITH_AI_TOOLS=0
for arg in "$@"; do
  case "$arg" in
    --start-only) START_ONLY=1 ;;
    --with-ai-tools) WITH_AI_TOOLS=1 ;;
  esac
done

export RATAN_VM_DIR="${RATAN_VM_DIR:-$HOME/.local/share/ratan-vm}"
mkdir -p "${RATAN_VM_DIR}"
chmod 700 "${RATAN_VM_DIR}" 2>/dev/null || true

SUDO=""
if [[ "$(id -u)" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

if [[ "$START_ONLY" -eq 0 ]]; then
  echo "🚀 Ratan OS Cloud VM Setup v2.9.0 (2026 AI-Native + bwrap Sandbox + Command Center + Hardened Loopback)"
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq --no-install-recommends \
    qemu-system-x86 qemu-utils websockify novnc bubblewrap curl jq tmux ripgrep shellcheck openssl nmap python3 python3-venv ca-certificates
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
if [[ "$WITH_AI_TOOLS" -eq 1 ]]; then
  echo "🤖 Optional 2026 AI Red-Team & Supply-Chain arsenal check:"
  vmctl ai-tools || true
  echo "   Install opt-in: pipx install garak pyrit deepteam | npm i -g promptfoo"
fi

bash "${ROOT}/.devcontainer/start-desktop.sh"
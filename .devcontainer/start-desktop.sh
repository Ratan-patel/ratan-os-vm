#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VM_DIR="${RATAN_VM_DIR:-${HOME}/.ratan-vm}"
ISO_PATH="${VM_DIR}/Ratan-OS-Lite-GUI-7.3-amd64.iso"
ISO_SHA256="687c763c7c139d6a9a8d6c86d24a241763eb9dcb1e75efc91ac16400116551f7"
MODE="${RATAN_VM_MODE:-ratan-gui}"
BIND_HOST="${RATAN_VM_BIND_HOST:-127.0.0.1}"
NOVNC_PORT="${RATAN_NOVNC_PORT:-6080}"
HUB_PORT="${RATAN_VM_HUB_PORT:-8090}"

if [[ "${RATAN_AUTO_START:-1}" != "1" ]]; then
  echo "RATAN_AUTO_START!=1; skipping automatic VM start. Run 'ratan-vm-desktop' to start."
  exit 0
fi

# Dynamically pick safe RAM & CPU defaults based on actual Codespace host
if [[ -z "${RATAN_VM_RAM:-}" ]]; then
  mem_kb="$(awk '/MemTotal/ {print $2}' /proc/meminfo 2>/dev/null || echo 4194304)"
  if (( mem_kb >= 12 * 1024 * 1024 )); then
    RATAN_VM_RAM="8192M"
  elif (( mem_kb >= 6 * 1024 * 1024 )); then
    RATAN_VM_RAM="3072M"
  else
    RATAN_VM_RAM="2048M"
  fi
fi

if [[ -z "${RATAN_VM_CPUS:-}" ]]; then
  host_cpus="$(nproc 2>/dev/null || echo 2)"
  if (( host_cpus > 4 )); then
    RATAN_VM_CPUS="4"
  else
    RATAN_VM_CPUS="${host_cpus}"
  fi
fi

export RATAN_VM_DIR="${VM_DIR}"
export RATAN_VM_BIND_HOST="${BIND_HOST}"
export RATAN_NOVNC_PORT="${NOVNC_PORT}"
export RATAN_VM_HUB_PORT="${HUB_PORT}"
export RATAN_VM_RAM
export RATAN_VM_CPUS

# 1) Start passwordless Ratan OS VM Command Center on loopback port 8090
COCKPIT_BIN=""
if command -v ratan-vm-cockpit >/dev/null 2>&1; then
  COCKPIT_BIN="$(command -v ratan-vm-cockpit)"
elif [[ -f "${SCRIPT_DIR}/../bin/vm-cockpit.py" ]]; then
  COCKPIT_BIN="${SCRIPT_DIR}/../bin/vm-cockpit.py"
fi

if [[ -n "${COCKPIT_BIN}" ]]; then
  pkill -f "ratan-vm-cockpit|vm-cockpit\.py" >/dev/null 2>&1 || true
  sleep 0.5
  nohup env VM_COCKPIT_TOKEN="" python3 "${COCKPIT_BIN}" \
    --host "${BIND_HOST}" --port "${HUB_PORT}" --novnc-port "${NOVNC_PORT}" \
    >/tmp/ratan-vm-cockpit.log 2>&1 </dev/null &
  disown "$!" 2>/dev/null || true
fi

# 2) Boot selected VM image (noVNC on port 6080)
case "${MODE}" in
  ratan-gui)
    if [[ -f "${ISO_PATH}" ]]; then
      actual_sha="$(sha256sum "${ISO_PATH}" | awk '{print $1}')"
      if [[ "${actual_sha}" != "${ISO_SHA256}" ]]; then
        echo "ERROR: ${ISO_PATH} SHA-256 mismatch! Re-run: bash .devcontainer/setup.sh" >&2
        exit 1
      fi
      vmctl start iso "${ISO_PATH}"
    else
      echo "ℹ️  Ratan OS Lite GUI ISO not found at ${ISO_PATH}; booting lightweight Alpine VM instead."
      echo "   Run 'bash .devcontainer/setup.sh' to fetch & verify Ratan OS Lite GUI 7.3 ISO."
      vmctl start alpine
    fi
    ;;
  ratansec)
    vmctl start ratansec
    ;;
  alpine)
    vmctl start alpine
    ;;
  *)
    echo "Unknown RATAN_VM_MODE='${MODE}' (use: ratan-gui | ratansec | alpine)" >&2
    exit 2
    ;;
esac

sleep 1
echo "========================================="
if curl -fsS "http://127.0.0.1:${HUB_PORT}/healthz" >/dev/null 2>&1; then
  echo "🎛️  VM Command Center : READY on port ${HUB_PORT} (direct login — no password)"
else
  echo "🎛️  VM Command Center : starting on port ${HUB_PORT} (log: /tmp/ratan-vm-cockpit.log)"
fi
echo "🖥️  noVNC Desktop     : port ${NOVNC_PORT} -> /vnc.html?autoconnect=1&resize=scale"
echo "🔁 Guest Forwards     : Cockpit ${RATAN_COCKPIT_PORT:-8000} | SSH ${RATAN_SSH_PORT:-2222}"
echo "========================================="

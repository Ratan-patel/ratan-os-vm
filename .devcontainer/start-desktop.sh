#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export RATAN_VM_DIR="${RATAN_VM_DIR:-$HOME/.local/share/ratan-vm}"
mkdir -p "${RATAN_VM_DIR}"
chmod 700 "${RATAN_VM_DIR}" 2>/dev/null || true

MODE="${RATAN_VM_MODE:-alpine}"
BIND_HOST="${RATAN_VM_BIND_HOST:-127.0.0.1}"
NOVNC_PORT="${RATAN_NOVNC_PORT:-6080}"
HUB_PORT="${RATAN_VM_HUB_PORT:-8090}"

if [[ "${RATAN_AUTO_START:-1}" != "1" ]]; then
  echo "RATAN_AUTO_START!=1; skipping automatic VM start."
  exit 0
fi

# 1) Start loopback-only Ratan OS VM Command Center on port 8090 (private Codespaces port).
COCKPIT_BIN=""
if command -v ratan-vm-cockpit >/dev/null 2>&1; then
  COCKPIT_BIN="$(command -v ratan-vm-cockpit)"
elif [[ -f "${SCRIPT_DIR}/../bin/vm-cockpit.py" ]]; then
  COCKPIT_BIN="${SCRIPT_DIR}/../bin/vm-cockpit.py"
fi

if [[ -n "${COCKPIT_BIN}" ]]; then
  pkill -f "ratan-vm-cockpit|vm-cockpit\.py" >/dev/null 2>&1 || true
  sleep 0.5
  nohup env RATAN_VM_DIR="${RATAN_VM_DIR}" VM_COCKPIT_TOKEN="" python3 "${COCKPIT_BIN}" \
    --host "${BIND_HOST}" --port "${HUB_PORT}" --novnc-port "${NOVNC_PORT}" \
    >/tmp/ratan-vm-cockpit.log 2>&1 </dev/null &
  disown "$!" 2>/dev/null || true
fi

# 2) Boot auto-sized VM if QEMU is available and not already running.
if command -v qemu-system-x86_64 >/dev/null 2>&1; then
  if ! vmctl status | grep -Fq "running"; then
    vmctl start "${MODE}" || echo "⚠ Auto-boot skipped (run 'vmctl start alpine' or 'vmctl start ratansec' manually)."
  else
    vmctl status
  fi
fi

# 3) Live health check on Command Center port 8090.
OK_HUB=0
for _ in 1 2 3 4 5 6 7 8; do
  if curl -fsS --max-time 1 "http://127.0.0.1:${HUB_PORT}/healthz" >/dev/null 2>&1; then
    OK_HUB=1
    break
  fi
  sleep 0.5
done

echo "=================================================================="
if [[ "$OK_HUB" -eq 1 ]]; then
  echo "🎛️  VM Command Center : LIVE on port ${HUB_PORT} (private loopback)"
else
  echo "🎛️  VM Command Center : not ready yet (check /tmp/ratan-vm-cockpit.log)"
fi
echo "🖥️  noVNC Desktop     : port ${NOVNC_PORT} (private)"
echo "🔁 Guest Forwards     : Cockpit ${RATAN_COCKPIT_PORT:-8000} | SSH ${RATAN_SSH_PORT:-2222} (private)"
echo "⚙️  Auto-Sizing       : $(vmctl profile | head -n 1)"
echo "=================================================================="
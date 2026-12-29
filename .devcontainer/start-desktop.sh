#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VM_DIR="${RATAN_VM_DIR:-${HOME}/.ratan-vm}"
ISO_PATH="${VM_DIR}/Ratan-OS-Lite-GUI-7.3-amd64.iso"
ISO_SHA256="687c763c7c139d6a9a8d6c86d24a241763eb9dcb1e75efc91ac16400116551f7"
MODE="${RATAN_VM_MODE:-ratan-gui}"
BIND_HOST="${RATAN_VM_BIND_HOST:-127.0.0.1}"
HUB_PORT="${RATAN_VM_HUB_PORT:-8090}"
VAJRA_PORT="${RATAN_VAJRA_PORT:-8080}"
RATANSEC_PORT="${RATAN_RATANSEC_PORT:-8000}"
NOVNC_PORT="${RATAN_NOVNC_PORT:-6080}"
GUEST_COCKPIT_PORT="${RATAN_COCKPIT_PORT:-8001}"
SUITE_DIR="${RATANSEC_SUITE_DIR:-/opt/ratansec-suite}"

DO_VM=1
DO_SUITE=1
for arg in "$@"; do
  case "$arg" in
    --suite-only) DO_VM=0 ;;
    --vm-only) DO_SUITE=0 ;;
    -h|--help)
      echo "Usage: ratan-workstation [--suite-only | --vm-only]"
      exit 0
      ;;
  esac
done

if [[ "${RATAN_AUTO_START:-1}" != "1" && $# -eq 0 ]]; then
  echo "RATAN_AUTO_START!=1; skipping automatic start. Run 'ratan-workstation' to start."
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
export RATAN_VM_HUB_PORT="${HUB_PORT}"
export RATAN_VAJRA_PORT="${VAJRA_PORT}"
export RATAN_RATANSEC_PORT="${RATANSEC_PORT}"
export RATAN_NOVNC_PORT="${NOVNC_PORT}"
export RATAN_COCKPIT_PORT="${GUEST_COCKPIT_PORT}"
export RATANSEC_SUITE_DIR="${SUITE_DIR}"
export RATAN_VM_RAM
export RATAN_VM_CPUS

# 1) Start Unified Workstation Command Center on loopback port 8090 (passwordless)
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

# 2) Start Operation Vajra v2.11 (:8080) & RatanSec OS v2.7 (:8000) passwordless on loopback
if [[ "${DO_SUITE}" == "1" && -d "${SUITE_DIR}" ]]; then
  # Operation Vajra v2.11.0 Web UI (direct login, Free Auto AI)
  if [[ -f "${SUITE_DIR}/vajra/server.py" ]]; then
    pkill -f "vajra/server\.py" >/dev/null 2>&1 || true
    sleep 0.4
    nohup env VAJRA_TOKEN="" python3 "${SUITE_DIR}/vajra/server.py" \
      --host "${BIND_HOST}" --port "${VAJRA_PORT}" \
      >/tmp/vajra.log 2>&1 </dev/null &
    disown "$!" 2>/dev/null || true
  fi

  # RatanSec OS v2.7.0 Dashboard (direct login, Free Auto AI)
  if [[ -f "${SUITE_DIR}/ratansec-os/start.sh" ]]; then
    OS_DIR="${SUITE_DIR}/ratansec-os"
    if [[ -f "${OS_DIR}/.env" && "${RATANSEC_KEEP_PASSWORD:-0}" != "1" ]]; then
      python3 - "${OS_DIR}/.env" "${BIND_HOST}" "${RATANSEC_PORT}" <<'WS_ENV_EOF'
import os, sys
from pathlib import Path

env_path = Path(sys.argv[1])
bind_host, port = sys.argv[2], sys.argv[3]
updates = {
    "APP_PASSWORD": "",
    "SUPERAGENT_API_TOKEN": "",
    "SUPERAGENT_MOBILE_TOKEN": "",
    "FREE_AI_FALLBACK": "1",
    "SUPERAGENT_FREE_AI": "1",
    "HOST": bind_host,
    "PORT": port,
}
lines = env_path.read_text(encoding="utf-8").splitlines()
seen, out = set(), []
for line in lines:
    st = line.strip()
    if st and not st.startswith("#") and "=" in st:
        k = st.split("=", 1)[0].strip()
        if k in updates:
            out.append(f"{k}={updates[k]}")
            seen.add(k)
            continue
    out.append(line)
for k, v in updates.items():
    if k not in seen:
        out.append(f"{k}={v}")
env_path.write_text("\n".join(out) + "\n", encoding="utf-8")
os.chmod(env_path, 0o600)
WS_ENV_EOF
    fi
    pkill -f "app\.webui" >/dev/null 2>&1 || true
    sleep 0.4
    if [[ -f "${OS_DIR}/.env" ]]; then
      nohup env HOST="${BIND_HOST}" PORT="${RATANSEC_PORT}" APP_PASSWORD="" FREE_AI_FALLBACK=1 \
        bash "${OS_DIR}/start.sh" >/tmp/ratansec.log 2>&1 </dev/null &
      disown "$!" 2>/dev/null || true
    fi
  fi
fi

# 3) Boot selected QEMU VM image (noVNC on :6080, guest Cockpit forwarded to :8001)
if [[ "${DO_VM}" == "1" ]]; then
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
fi

sleep 2
chk() { curl -fsS --max-time 2 "$1" >/dev/null 2>&1 && echo "READY (no password)" || echo "starting — check $2"; }

echo "============================================================"
echo "🛡️  RatanSec Unified Cloud Workstation v3.0.0"
echo "------------------------------------------------------------"
echo "  🎛️  Command Center : :${HUB_PORT}  — $(chk "http://127.0.0.1:${HUB_PORT}/healthz" "/tmp/ratan-vm-cockpit.log")"
echo "  ⚡ Operation Vajra : :${VAJRA_PORT}  — $(chk "http://127.0.0.1:${VAJRA_PORT}/healthz" "/tmp/vajra.log")"
echo "  🧠 RatanSec OS     : :${RATANSEC_PORT}  — $(chk "http://127.0.0.1:${RATANSEC_PORT}/api/status" "/tmp/ratansec.log")"
echo "  🖥️  noVNC Desktop   : :${NOVNC_PORT}  — /vnc.html?autoconnect=1&resize=scale"
echo "  🔁 Guest Forwards  : Cockpit :${GUEST_COCKPIT_PORT} | SSH :${RATAN_SSH_PORT:-2222}"
echo "  🧰 CLI Shortcuts   : ratan-workstation | vmctl | vajra | ratan-agent | superagent"
echo "============================================================"

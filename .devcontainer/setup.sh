#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VM_DIR="${RATAN_VM_DIR:-${HOME}/.ratan-vm}"
ISO_URL="https://github.com/Ratan-patel/ratan-os/releases/download/v7.3-gui/Ratan-OS-Lite-GUI-7.3-amd64.iso"
ISO_SHA256="687c763c7c139d6a9a8d6c86d24a241763eb9dcb1e75efc91ac16400116551f7"
ISO_PATH="${VM_DIR}/Ratan-OS-Lite-GUI-7.3-amd64.iso"

TOOLKIT_URL="https://github.com/Ratan-patel/ratan-os/releases/download/v1.4.1/ratan-os-1.4.1-scripts.zip"
TOOLKIT_SHA256="cb79c817b491eb8e92284d8bd07c36487ea553e66729e4dade98805c25094d21"
TOOLKIT_ZIP="${VM_DIR}/ratan-os-1.4.1-scripts.zip"
TOOLKIT_DIR="/opt/ratan-os"

echo "🚀 Ratan OS Cloud VM Setup v2.8.0 (Desktop + Command Center + SHA-256 Verified)"

export DEBIAN_FRONTEND=noninteractive
sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends -qq \
  ca-certificates curl unzip jq python3 qemu-system-x86 qemu-utils websockify novnc \
  nmap netcat-openbsd dnsutils iproute2

sudo install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl
sudo install -m 0755 "${ROOT}/bin/vm-cockpit.py" /usr/local/bin/ratan-vm-cockpit
sudo install -m 0755 "${ROOT}/.devcontainer/start-desktop.sh" /usr/local/bin/ratan-vm-desktop

umask 077
install -d -m 0700 "${VM_DIR}"

fetch_verified() {
  local url="$1"
  local dest="$2"
  local expected_sha="$3"
  local label="$4"

  if [[ -f "${dest}" ]]; then
    local existing_sha
    existing_sha="$(sha256sum "${dest}" | awk '{print $1}')"
    if [[ "${existing_sha}" == "${expected_sha}" ]]; then
      echo "✅ ${label} already present and SHA-256 verified."
      return 0
    fi
    echo "⚠️  Existing ${label} checksum mismatch; re-downloading..."
    rm -f "${dest}"
  fi

  local tmp="${dest}.part"
  rm -f "${tmp}"
  echo "⬇️  Downloading ${label}..."
  curl --fail --location --silent --show-error --retry 3 --retry-delay 2 \
    --proto '=https' --tlsv1.2 --connect-timeout 20 --max-time 600 \
    -o "${tmp}" "${url}"

  local actual_sha
  actual_sha="$(sha256sum "${tmp}" | awk '{print $1}')"
  if [[ "${actual_sha}" != "${expected_sha}" ]]; then
    rm -f "${tmp}"
    echo "ERROR: SHA-256 mismatch for ${label} (got ${actual_sha}, expected ${expected_sha})" >&2
    return 1
  fi
  mv -f "${tmp}" "${dest}"
  echo "✅ ${label} verified (SHA-256 OK)."
}

# Install Ratan OS Toolkit v1.4.1 (verified zip)
fetch_verified "${TOOLKIT_URL}" "${TOOLKIT_ZIP}" "${TOOLKIT_SHA256}" "Ratan OS Toolkit v1.4.1"
sudo install -d -m 0755 "${TOOLKIT_DIR}"
sudo unzip -oq "${TOOLKIT_ZIP}" -d "${TOOLKIT_DIR}"

# Link shell environment defaults for every Codespace terminal
sudo tee /etc/profile.d/ratan-vm.sh >/dev/null <<EOF
export RATAN_VM_DIR="\${RATAN_VM_DIR:-${VM_DIR}}"
export RATAN_VM_BIND_HOST="\${RATAN_VM_BIND_HOST:-127.0.0.1}"
export RATAN_NOVNC_PORT="\${RATAN_NOVNC_PORT:-6080}"
export RATAN_VM_HUB_PORT="\${RATAN_VM_HUB_PORT:-8090}"
export RATAN_COCKPIT_PORT="\${RATAN_COCKPIT_PORT:-8000}"
export RATAN_SSH_PORT="\${RATAN_SSH_PORT:-2222}"
EOF

# Pre-download verified Ratan OS Lite GUI 7.3 ISO (~697 MB) so desktop boots immediately
if [[ "${RATAN_PREFETCH_OS:-1}" == "1" ]]; then
  fetch_verified "${ISO_URL}" "${ISO_PATH}" "${ISO_SHA256}" "Ratan OS Lite GUI 7.3 ISO (~697 MB)"
fi

echo "========================================="
echo "✅ Ratan OS Cloud VM v2.8.0 ready!"
echo "   VM dir  : ${VM_DIR}"
echo "   OS ISO  : ${ISO_PATH}"
echo "   Toolkit : ${TOOLKIT_DIR}"
echo "   Cockpit : ratan-vm-cockpit   (port 8090 — direct login, no password)"
echo "   Desktop : ratan-vm-desktop   (port 6080 — /vnc.html?autoconnect=1&resize=scale)"
echo "   Other   : vmctl start alpine | vmctl start ratansec | vmctl status | vmctl harden-check --strict"
echo "========================================="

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

SUITE_DIR="${RATANSEC_SUITE_DIR:-/opt/ratansec-suite}"
SUITE_REPO="https://github.com/Ratan-patel/Ratan-patel.github.io.git"
SUITE_BRANCH="${RATANSEC_SUITE_BRANCH:-feat/cybersec-upgrade}"

echo "🚀 RatanSec Unified Cloud Workstation Setup v3.0.0 (VM + Operation Vajra + RatanSec OS)"

export DEBIAN_FRONTEND=noninteractive
sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends -qq \
  ca-certificates curl git unzip jq python3 python3-venv python3-pip \
  qemu-system-x86 qemu-utils websockify novnc \
  nmap netcat-openbsd dnsutils iproute2 whois

sudo install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl
sudo install -m 0755 "${ROOT}/bin/vm-cockpit.py" /usr/local/bin/ratan-vm-cockpit
sudo install -m 0755 "${ROOT}/.devcontainer/start-desktop.sh" /usr/local/bin/ratan-vm-desktop
sudo install -m 0755 "${ROOT}/.devcontainer/start-desktop.sh" /usr/local/bin/ratan-workstation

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

# 1) Install Ratan OS Toolkit v1.4.1 (verified zip)
fetch_verified "${TOOLKIT_URL}" "${TOOLKIT_ZIP}" "${TOOLKIT_SHA256}" "Ratan OS Toolkit v1.4.1"
sudo install -d -m 0755 "${TOOLKIT_DIR}"
sudo unzip -oq "${TOOLKIT_ZIP}" -d "${TOOLKIT_DIR}"

# 2) Install Unified Suite: Operation Vajra v2.11 + RatanSec OS v2.7 + SuperAgent v2.7 + RATAN CLI v2.8
if [[ ! -d "${SUITE_DIR}/.git" ]]; then
  sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" "${SUITE_DIR}"
  echo "⬇️  Cloning RatanSec Suite (${SUITE_BRANCH}, fallback main)..."
  if ! git clone --depth 1 --branch "${SUITE_BRANCH}" "${SUITE_REPO}" "${SUITE_DIR}" 2>/dev/null; then
    rm -rf "${SUITE_DIR:?}/"* "${SUITE_DIR:?}/".[!.]* 2>/dev/null || true
    git clone --depth 1 --branch main "${SUITE_REPO}" "${SUITE_DIR}"
  fi
else
  echo "✅ RatanSec Suite already present at ${SUITE_DIR}; refreshing..."
  git -C "${SUITE_DIR}" pull --ff-only >/dev/null 2>&1 || true
fi

# Bootstrap RatanSec OS venv & passwordless direct-login .env (best-effort)
if [[ -f "${SUITE_DIR}/ratansec-os/setup.sh" ]]; then
  echo "⚙️  Preparing RatanSec OS v2.7 (passwordless loopback + Free Auto AI)..."
  CODESPACES=true bash "${SUITE_DIR}/ratansec-os/setup.sh" --no-tools --no-start --no-password || \
    echo "⚠️  RatanSec OS setup had a non-fatal warning; check suite logs."
fi

# Install CLI shortcuts for every Codespace terminal
sudo tee /usr/local/bin/vajra >/dev/null <<EOF
#!/usr/bin/env bash
cd "${SUITE_DIR}/vajra" || exit 1
exec python3 vajra.py "\$@"
EOF
sudo tee /usr/local/bin/ratan-agent >/dev/null <<EOF
#!/usr/bin/env bash
exec python3 "${SUITE_DIR}/ratan-agent/ratan.py" "\$@"
EOF
sudo tee /usr/local/bin/superagent >/dev/null <<EOF
#!/usr/bin/env bash
cd "${SUITE_DIR}/ratansec-os" || exit 1
exec env CODESPACES=true HOST=127.0.0.1 bash scripts/superagent.sh "\$@"
EOF
sudo chmod 0755 /usr/local/bin/vajra /usr/local/bin/ratan-agent /usr/local/bin/superagent

# Link shell environment defaults for every Codespace terminal
sudo tee /etc/profile.d/ratan-vm.sh >/dev/null <<EOF
export RATAN_VM_DIR="\${RATAN_VM_DIR:-${VM_DIR}}"
export RATAN_VM_BIND_HOST="\${RATAN_VM_BIND_HOST:-127.0.0.1}"
export RATAN_VM_HUB_PORT="\${RATAN_VM_HUB_PORT:-8090}"
export RATAN_VAJRA_PORT="\${RATAN_VAJRA_PORT:-8080}"
export RATAN_RATANSEC_PORT="\${RATAN_RATANSEC_PORT:-8000}"
export RATAN_NOVNC_PORT="\${RATAN_NOVNC_PORT:-6080}"
export RATAN_COCKPIT_PORT="\${RATAN_COCKPIT_PORT:-8001}"
export RATAN_SSH_PORT="\${RATAN_SSH_PORT:-2222}"
export RATANSEC_SUITE_DIR="\${RATANSEC_SUITE_DIR:-${SUITE_DIR}}"
EOF

# 3) Pre-download verified Ratan OS Lite GUI 7.3 ISO (~697 MB) so desktop boots immediately
if [[ "${RATAN_PREFETCH_OS:-1}" == "1" ]]; then
  fetch_verified "${ISO_URL}" "${ISO_PATH}" "${ISO_SHA256}" "Ratan OS Lite GUI 7.3 ISO (~697 MB)"
fi

echo "========================================="
echo "✅ RatanSec Unified Cloud Workstation v3.0.0 ready!"
echo "   Command Center : :8090  (ratan-vm-cockpit — direct login, no password)"
echo "   Operation Vajra: :8080  (v2.11.0, 60 tools — direct login, no password)"
echo "   RatanSec OS    : :8000  (v2.7.0 — direct login, no password)"
echo "   Ratan OS VM    : :6080  (Lite GUI 7.3 noVNC desktop, 8 GB RAM on 16 GB host)"
echo "   Guest Forwards : Cockpit :8001 | SSH :2222"
echo "   CLI Shortcuts  : ratan-workstation | vmctl | vajra | ratan-agent | superagent"
echo "========================================="

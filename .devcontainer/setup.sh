#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "🚀 Ratan OS VM Setup v2.7.0 (Hardened + Verified Assets)"

export DEBIAN_FRONTEND=noninteractive
sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends -qq \
  qemu-system-x86 qemu-utils websockify novnc curl

sudo install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl

if [[ "${RATAN_AUTO_START:-0}" == "1" ]]; then
  vmctl start alpine
  echo "========================================="
  echo "✅ Cloud VM LIVE on ${RATAN_VM_BIND_HOST:-127.0.0.1}:${RATAN_NOVNC_PORT:-6080} (noVNC)"
  echo "   Use: vmctl status | vmctl start ratansec | vmctl stop"
  echo "========================================="
else
  echo "========================================="
  echo "✅ vmctl v2.7.0 installed (auto-start disabled by default)."
  echo "   Start VM: vmctl start alpine  (or set RATAN_AUTO_START=1)"
  echo "   Audit   : vmctl harden-check --strict"
  echo "========================================="
fi

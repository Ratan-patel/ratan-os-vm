#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "🚀 Ratan OS VM Setup v2.0 (Fast Boot + Verified Assets)"

sudo apt-get update -qq
sudo apt-get install -y -qq qemu-system-x86 qemu-utils websockify novnc curl

sudo install -m 0755 "${ROOT}/bin/vmctl" /usr/local/bin/vmctl

# Boot fast Alpine Linux lab image on port 6080 by default.
# Run `vmctl start ratansec` anytime to switch to the full RatanSec OS qcow2 image.
vmctl start alpine

echo "========================================="
echo "✅ Cloud VM LIVE on port 6080 (noVNC)"
echo "   Use: vmctl status | vmctl start ratansec | vmctl stop"
echo "========================================="

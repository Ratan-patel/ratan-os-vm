#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

export RATAN_VM_DIR="$TMPDIR_TEST/vm"

echo "1. Syntax check..."
bash -n "$ROOT/bin/vmctl" "$ROOT/.devcontainer/setup.sh"
python3 -m json.tool "$ROOT/.devcontainer/devcontainer.json" >/dev/null

echo "2. Help, status, doctor, version, releases..."
"$ROOT/bin/vmctl" help | grep -q "snapshot"
"$ROOT/bin/vmctl" version | grep -q "vmctl 2.1.0"
"$ROOT/bin/vmctl" releases | grep -q "ratansec-os-1.0.0-amd64.qcow2"
"$ROOT/bin/vmctl" status | grep -q "QEMU"
"$ROOT/bin/vmctl" doctor | grep -q "ACCEL"

echo "3. Checksum verify pass & mismatch detection..."
echo "ratan-vm-checksum-test" > "$TMPDIR_TEST/sample.img"
HASH="$(sha256sum "$TMPDIR_TEST/sample.img" | awk '{print $1}')"
"$ROOT/bin/vmctl" verify "$TMPDIR_TEST/sample.img" "$HASH" | grep -q "$HASH"
if "$ROOT/bin/vmctl" verify "$TMPDIR_TEST/sample.img" "00000000" >/dev/null 2>&1; then
  echo "FAIL: mismatch should fail" >&2
  exit 1
fi

echo "ratan-os-vm tests PASSED."

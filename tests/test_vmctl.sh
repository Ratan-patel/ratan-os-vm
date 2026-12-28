#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

export RATAN_VM_DIR="$TMPDIR_TEST/vm"

echo "1. Syntax check..."
bash -n "$ROOT/bin/vmctl" "$ROOT/.devcontainer/setup.sh"
python3 -m json.tool "$ROOT/.devcontainer/devcontainer.json" >/dev/null

echo "2. Help, status, doctor, version, releases, checksums, portcheck, info..."
"$ROOT/bin/vmctl" help | grep -q "snapshot"
"$ROOT/bin/vmctl" version | grep -q "vmctl 2.7.0"
"$ROOT/bin/vmctl" releases | grep -q "ratansec-os-1.0.0-amd64.qcow2"
"$ROOT/bin/vmctl" checksums | grep -q "SHA256SUMS"
"$ROOT/bin/vmctl" portcheck | grep -q "ssh"
"$ROOT/bin/vmctl" hardening-profile | grep -q "sandbox"
"$ROOT/bin/vmctl" triage 9.2 42 kev | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["priority"]=="P0-Immediate" and d["eu_cra_24h"] is True'
printf '{"bomFormat":"CycloneDX","specVersion":"1.7","components":[{"name":"X25519MLKEM768"}]}\n' > "$TMPDIR_TEST/cbom.json"
"$ROOT/bin/vmctl" verify-sbom "$TMPDIR_TEST/cbom.json" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["ok"] and d["specVersion"]=="1.7" and d["pqc_components"]==1'
"$ROOT/bin/vmctl" harden-check --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["version"]=="2.7.0" and d["check"]=="harden-check" and "host_pqc_ssh_kex" in d and "pqc_standards" in d and "hardening_score" in d and "running_as_root" in d'
"$ROOT/bin/vmctl" info --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["version"]=="2.7.0" and "ports" in d'
"$ROOT/bin/vmctl" env | grep -q "RATAN_VM_DIR="
"$ROOT/bin/vmctl" status | grep -q "QEMU"
DOCTOR_OUT="$("$ROOT/bin/vmctl" doctor)"
grep -q "ACCEL" <<< "$DOCTOR_OUT"

echo "3. Checksum verify pass & mismatch detection..."
echo "ratan-vm-checksum-test" > "$TMPDIR_TEST/sample.img"
HASH="$(sha256sum "$TMPDIR_TEST/sample.img" | awk '{print $1}')"
"$ROOT/bin/vmctl" verify "$TMPDIR_TEST/sample.img" "$HASH" | grep -q "$HASH"
if "$ROOT/bin/vmctl" verify "$TMPDIR_TEST/sample.img" "00000000" >/dev/null 2>&1; then
  echo "FAIL: mismatch should fail" >&2
  exit 1
fi

echo "4. ISO 9660 header checker test..."
if [[ -f "$ROOT/../ratan-os/scripts/build_data_iso.py" ]]; then
  mkdir -p "$TMPDIR_TEST/isodir"
  echo "hello iso" > "$TMPDIR_TEST/isodir/hello.txt"
  python3 "$ROOT/../ratan-os/scripts/build_data_iso.py" "$TMPDIR_TEST/isodir" "$TMPDIR_TEST/test.iso" --volume-id "TEST_ISO" --verify >/dev/null
  "$ROOT/bin/vmctl" check-iso "$TMPDIR_TEST/test.iso" | grep -q "joliet=True"
fi

echo "ratan-os-vm tests PASSED."

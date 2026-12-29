#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

export RATAN_VM_DIR="$TMPDIR_TEST/vm"

echo "1. Syntax & JSON checks..."
bash -n "$ROOT/bin/vmctl" "$ROOT/.devcontainer/setup.sh"
python3 -m json.tool "$ROOT/.devcontainer/devcontainer.json" >/dev/null
python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
assert d["hostRequirements"]["memory"] == "4gb"
for p in ("6080", "8000", "2222"):
    assert d["portsAttributes"][p]["visibility"] == "private", p
' "$ROOT/.devcontainer/devcontainer.json"

echo "2. Help, status, doctor, version, releases, checksums, portcheck, info, profile..."
"$ROOT/bin/vmctl" help | grep -q "snapshot"
"$ROOT/bin/vmctl" version | grep -q "vmctl 2.8.0"
"$ROOT/bin/vmctl" releases | grep -q "ratansec-os-1.0.0-amd64.qcow2"
"$ROOT/bin/vmctl" checksums | grep -q "SHA256SUMS"
"$ROOT/bin/vmctl" portcheck | grep -q "ssh"
"$ROOT/bin/vmctl" hardening-profile | grep -q "sandbox"
"$ROOT/bin/vmctl" escape-check | grep -q "127.0.0.1:0"
"$ROOT/bin/vmctl" audit localhost:2222 | grep -q "post-boot audit target"

# Verify 4GB / 8GB / 16GB auto-sizing profiles
RATAN_HOST_RAM_MB=4096 RATAN_HOST_CPUS=2 "$ROOT/bin/vmctl" profile --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["profile"]=="4gb-lite" and d["recommended"]["alpine_ram"]=="2048M" and d["recommended"]["vcpus"]==2'
RATAN_HOST_RAM_MB=8192 RATAN_HOST_CPUS=2 "$ROOT/bin/vmctl" profile --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["profile"]=="8gb-standard" and d["recommended"]["ratansec_ram"]=="4096M"'
RATAN_HOST_RAM_MB=16384 RATAN_HOST_CPUS=4 "$ROOT/bin/vmctl" profile --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["profile"]=="16gb-pro" and d["recommended"]["alpine_ram"]=="6144M" and d["recommended"]["ratansec_ram"]=="8192M" and d["recommended"]["vcpus"]==4'

"$ROOT/bin/vmctl" triage 9.2 42 kev | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["priority"]=="P0-Immediate" and d["eu_cra_24h"] is True'

# CycloneDX 1.7 SBOM + OpenVEX + verify-sbom
"$ROOT/bin/vmctl" sbom "$TMPDIR_TEST" > "$TMPDIR_TEST/sbom.json"
"$ROOT/bin/vmctl" verify-sbom "$TMPDIR_TEST/sbom.json" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["ok"] and d["specVersion"]=="1.7" and d["pqc_components"]>=3'
"$ROOT/bin/vmctl" vex "$TMPDIR_TEST/sbom.json" not_affected | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["@context"]=="https://openvex.dev/ns/v0.2.0" and d["statements"][0]["status"]=="not_affected"'

# Sandbox / isolate persistence across invocations
"$ROOT/bin/vmctl" sandbox on >/dev/null
"$ROOT/bin/vmctl" isolate on >/dev/null
"$ROOT/bin/vmctl" sandbox status | grep -q "sandbox=on"
"$ROOT/bin/vmctl" isolate status | grep -q "isolated=on"
"$ROOT/bin/vmctl" sandbox off >/dev/null
"$ROOT/bin/vmctl" isolate off >/dev/null

# Secret descriptor creation (must not echo plaintext passphrase, chmod 600)
ENC_OUT="$("$ROOT/bin/vmctl" encrypt setup "$TMPDIR_TEST/enc.qcow2" "SuperSecretLabPass99!")"
if grep -q "SuperSecretLabPass99!" <<< "$ENC_OUT"; then
  echo "FAIL: passphrase leaked to stdout" >&2
  exit 1
fi
[[ "$(stat -c '%a' "$RATAN_VM_DIR/disk-secret.json")" == "600" ]]

"$ROOT/bin/vmctl" harden-check --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["version"]=="2.8.0" and d["check"]=="harden-check" and len(d["recommendations"])>=3 and "pqc_standards" in d'
"$ROOT/bin/vmctl" info --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["version"]=="2.8.0" and "auto_sizing" in d and "ports" in d'
"$ROOT/bin/vmctl" env | grep -q "RATAN_VM_DIR="
"$ROOT/bin/vmctl" status | grep -q "QEMU"
DOCTOR_OUT="$("$ROOT/bin/vmctl" doctor)"
grep -q "ACCEL" <<< "$DOCTOR_OUT"

echo "3. Checksum verify, attestation log & mismatch detection..."
echo "ratan-vm-checksum-test" > "$TMPDIR_TEST/sample.img"
HASH="$(sha256sum "$TMPDIR_TEST/sample.img" | awk '{print $1}')"
"$ROOT/bin/vmctl" verify "$TMPDIR_TEST/sample.img" "$HASH" | grep -q "$HASH"
"$ROOT/bin/vmctl" measure | grep -q "$HASH"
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
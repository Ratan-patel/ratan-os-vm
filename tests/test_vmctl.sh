#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VMCTL="${ROOT}/bin/vmctl"
TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf -- "$TMPDIR_TEST"' EXIT

# Helper to clean up any background mock PIDs spawned during tests
MOCK_PIDS=()
cleanup_mocks() {
  local pid
  for pid in "${MOCK_PIDS[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -KILL "$pid" 2>/dev/null || true
    fi
  done
  rm -rf -- "$TMPDIR_TEST"
}
trap cleanup_mocks EXIT

echo "1. Syntax & static manifest checks..."
bash -n "$VMCTL" "${ROOT}/.devcontainer/setup.sh" "${ROOT}/tests/test_vmctl.sh"
python3 -m json.tool "${ROOT}/.devcontainer/devcontainer.json" >/dev/null
python3 -c 'import xml.etree.ElementTree as ET, sys; ET.parse(sys.argv[1])' "${ROOT}/android/app/src/main/AndroidManifest.xml"

echo "2. Read-only commands do NOT create VM_DIR..."
RO_VM_DIR="${TMPDIR_TEST}/fresh_ro_vm"
SYNTH_ISO="${TMPDIR_TEST}/ro_sample.iso"
python3 - "$SYNTH_ISO" <<'PY'
import struct, sys
pvd = bytearray(2048)
pvd[0] = 1
pvd[1:6] = b"CD001"
pvd[40:72] = b"RO_TEST".ljust(32, b" ")
struct.pack_into("<I", pvd, 80, 18)
term = bytearray(2048)
term[0] = 255
term[1:6] = b"CD001"
with open(sys.argv[1], "wb") as fh:
    fh.write(b"\x00" * (16 * 2048))
    fh.write(pvd)
    fh.write(term)
PY

RATAN_VM_DIR="$RO_VM_DIR" bash -c '
  set -Eeuo pipefail
  vmctl="$1"
  iso="$2"
  "$vmctl" help >/dev/null
  "$vmctl" version >/dev/null
  "$vmctl" env >/dev/null
  "$vmctl" releases >/dev/null
  "$vmctl" checksums >/dev/null
  "$vmctl" portcheck >/dev/null
  "$vmctl" info >/dev/null
  "$vmctl" info --json >/dev/null
  "$vmctl" check-iso "$iso" >/dev/null
  "$vmctl" harden-check >/dev/null
  "$vmctl" harden-check --json >/dev/null
  "$vmctl" harden-check --sarif >/dev/null
  "$vmctl" status >/dev/null
  "$vmctl" doctor >/dev/null
  "$vmctl" logs >/dev/null
  "$vmctl" snapshot list >/dev/null
' _ "$VMCTL" "$SYNTH_ISO"

if [[ -e "$RO_VM_DIR" ]]; then
  echo "FAIL: read-only commands created VM_DIR ($RO_VM_DIR)" >&2
  exit 1
fi

echo "3. Help, version, releases, checksums, info, status, doctor..."
export RATAN_VM_DIR="${TMPDIR_TEST}/vm"
HELP_OUT="$("$VMCTL" help)"
grep -q -- "--sarif" <<< "$HELP_OUT"
VER_OUT="$("$VMCTL" version)"
grep -q "vmctl 2.8.0" <<< "$VER_OUT"
REL_OUT="$("$VMCTL" releases)"
grep -q "ratansec-os-1.0.0-amd64.qcow2" <<< "$REL_OUT"
grep -q "v1.4.1/ratan-os-1.4.1-scripts.zip" <<< "$REL_OUT"
SUM_OUT="$("$VMCTL" checksums)"
grep -q "SHA256SUMS" <<< "$SUM_OUT"
grep -q "ratan-os-vm.*v2.4.0/SHA256SUMS.txt" <<< "$SUM_OUT"
PC_OUT="$("$VMCTL" portcheck)"
grep -q "ssh" <<< "$PC_OUT"
"$VMCTL" info --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["version"]=="2.8.0" and d["bind_host"]=="127.0.0.1" and "ports" in d'
ST_OUT="$("$VMCTL" status)"
grep -q "QEMU" <<< "$ST_OUT"
DOCTOR_OUT="$("$VMCTL" doctor)"
grep -q "ACCEL" <<< "$DOCTOR_OUT"

echo "4. validate_https_url SSRF bypass matrix..."
python3 - "$VMCTL" <<'PY'
import re, subprocess, sys

src = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"(?ms)^validate_https_url\(\) \{.*?^PY\n\}", src)
assert m, "Could not extract validate_https_url"
val_fn = m.group(0)
assert "\nPY\n}" in val_fn, "Extracted validate_https_url is truncated"

blocked = [
    "http://github.com/file.iso",
    "ftp://github.com/file.iso",
    "https:///no-host",
    "https://",
    "https://user:pass@github.com/a",
    "https://@github.com/a",
    "https://localhost/a",
    "https://foo.localhost/a",
    "https://localhost.localdomain/a",
    "https://metadata/a",
    "https://metadata.goog/a",
    "https://metadata.google.internal/a",
    "https://169.254.169.254/latest/meta-data",
    "https://100.64.0.1/a",
    "https://100.100.100.200/a",
    "https://224.0.0.1/a",
    "https://192.0.2.1/a",
    "https://198.51.100.1/a",
    "https://203.0.113.1/a",
    "https://198.18.0.1/a",
    "https://2130706433/a",
    "https://0x7f000001/a",
    "https://0177.0.0.1/a",
    "https://127.1/a",
    "https://0x7f.0.0.1/a",
    "https://[::1]/a",
    "https://[::ffff:127.0.0.1]/a",
    "https://[64:ff9b::1]/a",
    "https://[2002:7f00:1::]/a",
    "https://[fec0::1]/a",
    "https://[ff02::1]/a",
    "https://[fe80::1%25eth0]/a",
]
allowed = [
    "https://github.com/Ratan-patel/ratan-os/releases/download/v1.4.1/ratan-os-1.4.1-scripts.zip",
    "https://dl-cdn.alpinelinux.org/alpine/v3.21/releases/x86_64/alpine-virt-3.21.0-x86_64.iso",
]

for url in blocked:
    r = subprocess.run(["bash", "-c", f"{val_fn}\nvalidate_https_url \"$1\"", "_", url], capture_output=True, text=True)
    assert r.returncode != 0 and "BLOCKED:" in r.stderr, f"Expected BLOCKED for {url}, got rc={r.returncode}, stderr={r.stderr!r}"

for url in allowed:
    r = subprocess.run(["bash", "-c", f"{val_fn}\nvalidate_https_url \"$1\"", "_", url], capture_output=True, text=True)
    assert r.returncode == 0, f"Expected ALLOW for {url}, stderr={r.stderr}"

print(f"SSRF matrix OK ({len(blocked)} blocked, {len(allowed)} allowed)")
PY

echo "5. cmd_env custom RAM/CPUS/BIND_HOST & injection-safe eval..."
PWN_MARKER="${TMPDIR_TEST}/pwned_marker"
EVIL_DIR="${TMPDIR_TEST}/vm; touch ${PWN_MARKER}"
EVAL_RES="$(
  RATAN_VM_DIR="$EVIL_DIR" \
  RATAN_VM_RAM="4096M" \
  RATAN_VM_CPUS="4" \
  RATAN_VM_BIND_HOST="::1" \
  bash -c '
    set -Eeuo pipefail
    eval "$("$1" env)"
    printf "%s|%s|%s|%s\n" "$RATAN_VM_DIR" "$RATAN_VM_RAM" "$RATAN_VM_CPUS" "$RATAN_VM_BIND_HOST"
  ' _ "$VMCTL"
)"
if [[ -e "$PWN_MARKER" ]]; then
  echo "FAIL: cmd_env allowed command injection!" >&2
  exit 1
fi
[[ "$EVAL_RES" == "${EVIL_DIR}|4096M|4|::1" ]] || {
  echo "FAIL: unexpected cmd_env eval output: $EVAL_RES" >&2
  exit 1
}

echo "6. cmd_verify (case-insensitive 64-hex, invalid hex, --manifest)..."
SAMPLE="${TMPDIR_TEST}/sample.img"
echo "ratan-vm-checksum-test" > "$SAMPLE"
HASH_LC="$(sha256sum "$SAMPLE" | awk '{print tolower($1)}')"
HASH_UC="${HASH_LC^^}"
VER_LC_OUT="$("$VMCTL" verify "$SAMPLE" "$HASH_LC")"
grep -q "$HASH_LC" <<< "$VER_LC_OUT"
VER_UC_OUT="$("$VMCTL" verify "$SAMPLE" "$HASH_UC")"
grep -q "$HASH_LC" <<< "$VER_UC_OUT"
if "$VMCTL" verify "$SAMPLE" "00000000" >/dev/null 2>&1; then
  echo "FAIL: short/invalid hex should fail" >&2
  exit 1
fi
BAD_HASH="0000000000000000000000000000000000000000000000000000000000000000"
if "$VMCTL" verify "$SAMPLE" "$BAD_HASH" >/dev/null 2>&1; then
  echo "FAIL: 64-hex mismatch should fail" >&2
  exit 1
fi
MANIFEST_OK="${TMPDIR_TEST}/SHA256SUMS.txt"
printf '%s *./sample.img\n' "$HASH_UC" > "$MANIFEST_OK"
VER_MAN_OUT="$("$VMCTL" verify "$SAMPLE" --manifest "$MANIFEST_OK")"
grep -q "MANIFEST_OK" <<< "$VER_MAN_OUT"
MANIFEST_BAD="${TMPDIR_TEST}/SHA256SUMS.bad"
printf '%s  sample.img\n' "$BAD_HASH" > "$MANIFEST_BAD"
if "$VMCTL" verify "$SAMPLE" --manifest "$MANIFEST_BAD" >/dev/null 2>&1; then
  echo "FAIL: manifest mismatch should fail" >&2
  exit 1
fi
MANIFEST_DUP="${TMPDIR_TEST}/SHA256SUMS.dup"
printf '%s  sample.img\n%s  sample.img\n' "$HASH_LC" "$BAD_HASH" > "$MANIFEST_DUP"
if "$VMCTL" verify "$SAMPLE" --manifest "$MANIFEST_DUP" >/dev/null 2>&1; then
  echo "FAIL: conflicting manifest entries should fail" >&2
  exit 1
fi

echo "7. harden-check (--json, --sarif, --strict, group-bit 0750/0660, PQC split)..."
"$VMCTL" harden-check --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["version"] == "2.8.0"
assert d["check"] == "harden-check"
for key in (
    "host_pqc_ssh_kex",
    "host_pqc_ssh_kex_mlkem",
    "host_pqc_ssh_kex_sntrup761",
    "effective_ssh_kex_mlkem",
    "effective_ssh_kex_sntrup761",
    "bind_host",
    "bind_is_loopback",
    "ssh_strict",
    "running_vm_accel",
    "hardening_score",
    "grade",
    "findings",
):
    assert key in d, f"missing {key}"
'

"$VMCTL" harden-check --sarif | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert s["version"] == "2.1.0"
assert "sarif-2.1.0" in s["$schema"]
run = s["runs"][0]
rules = run["tool"]["driver"]["rules"]
assert len(rules) >= 8
rule_ids = {r["id"] for r in rules}
for r in rules:
    assert "shortDescription" in r and "text" in r["shortDescription"]
for res in run["results"]:
    assert res["ruleId"] in rule_ids
    assert res["locations"][0]["physicalLocation"]["artifactLocation"]["uri"]
'

PERM_DIR="${TMPDIR_TEST}/perm_vm"
install -d -m 0750 "$PERM_DIR"
touch "${PERM_DIR}/ratan-disk.qcow2"
chmod 0660 "${PERM_DIR}/ratan-disk.qcow2"
RATAN_VM_DIR="$PERM_DIR" "$VMCTL" harden-check --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
ids = {f["id"] for f in d["findings"]}
assert "VMCTL-VMDIR-PERMS" in ids, f"expected VMCTL-VMDIR-PERMS for 0750, got {ids}"
assert "VMCTL-DISK-PERMS" in ids, f"expected VMCTL-DISK-PERMS for 0660, got {ids}"
'

if RATAN_VM_BIND_HOST="0.0.0.0" "$VMCTL" harden-check --json --strict >"${TMPDIR_TEST}/hc_nonloop.json"; then
  echo "FAIL: --strict should exit non-zero for non-loopback bind host" >&2
  exit 1
fi
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert any(f["id"]=="VMCTL-BIND-NON-LOOPBACK" for f in d["findings"])' "${TMPDIR_TEST}/hc_nonloop.json"

if RATAN_SSH_STRICT="no" "$VMCTL" harden-check --json --strict >/dev/null; then
  echo "FAIL: --strict should exit non-zero for RATAN_SSH_STRICT=no" >&2
  exit 1
fi

MOCK_PQC_BIN="${TMPDIR_TEST}/mock_pqc_bin"
mkdir -p "$MOCK_PQC_BIN"
cat > "${MOCK_PQC_BIN}/ssh" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-Q" && "${2:-}" == "kex" ]]; then
  printf 'mlkem768x25519-sha256\nsntrup761x25519-sha512@openssh.com\n'
elif [[ "${1:-}" == "-G" ]]; then
  printf 'kexalgorithms curve25519-sha256\n'
fi
EOF
chmod +x "${MOCK_PQC_BIN}/ssh"
PATH="${MOCK_PQC_BIN}:${PATH}" "$VMCTL" harden-check --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["host_pqc_ssh_kex_mlkem"] is True
assert d["host_pqc_ssh_kex_sntrup761"] is True
assert d["effective_ssh_kex_mlkem"] is False
assert d["effective_ssh_kex_sntrup761"] is False
assert any(f["id"] == "VMCTL-PQC-KEX-DISABLED" for f in d["findings"])
'

echo "8. cmd_snapshot validation & running-VM guards..."
SNAP_VM_DIR="${TMPDIR_TEST}/snap_vm"
for bad_name in "" "-flag" ".." "." "bad;cmd" "a/b" "$(printf 'a%.0s' {1..65})"; do
  if RATAN_VM_DIR="$SNAP_VM_DIR" "$VMCTL" snapshot create "$bad_name" >/dev/null 2>&1; then
    echo "FAIL: snapshot name '${bad_name}' should be rejected" >&2
    exit 1
  fi
done
if RATAN_VM_DIR="$SNAP_VM_DIR" "$VMCTL" snapshot create >/dev/null 2>&1; then
  echo "FAIL: missing snapshot name should be rejected" >&2
  exit 1
fi
[[ ! -e "$SNAP_VM_DIR" ]] || { echo "FAIL: invalid snapshot created VM_DIR" >&2; exit 1; }

install -d -m 0700 "$SNAP_VM_DIR"
MOCK_QEMU_PROC="${TMPDIR_TEST}/mock_qemu_proc"
cat > "$MOCK_QEMU_PROC" <<'EOF'
#!/usr/bin/env bash
sleep 60
EOF
chmod +x "$MOCK_QEMU_PROC"
"$MOCK_QEMU_PROC" qemu-system-x86_64 >/dev/null 2>&1 &
FAKE_QEMU_PID=$!
MOCK_PIDS+=("$FAKE_QEMU_PID")
echo "$FAKE_QEMU_PID" > "${SNAP_VM_DIR}/qemu.pid"
touch "${SNAP_VM_DIR}/ratan-disk.qcow2"
for op in create restore delete; do
  if RATAN_VM_DIR="$SNAP_VM_DIR" "$VMCTL" snapshot "$op" clean_1 >/dev/null 2>&1; then
    echo "FAIL: snapshot ${op} should be refused while QEMU is running" >&2
    exit 1
  fi
done
kill -TERM "$FAKE_QEMU_PID" 2>/dev/null || true
wait "$FAKE_QEMU_PID" 2>/dev/null || true
rm -f -- "${SNAP_VM_DIR}/qemu.pid"

echo "9. cmd_download (toolkit v1.4.1, TLS flags, .part cleanup, mismatch delete)..."
MOCK_DL_BIN="${TMPDIR_TEST}/mock_dl_bin"
mkdir -p "$MOCK_DL_BIN"
CURL_LOG="${TMPDIR_TEST}/curl_args.log"
cat > "${MOCK_DL_BIN}/curl" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "${CURL_LOG}"
out=""
while [[ \$# -gt 0 ]]; do
  if [[ "\$1" == "-o" ]]; then
    out="\$2"
    shift 2
  else
    shift
  fi
done
if [[ "\${MOCK_CURL_FAIL:-0}" == "1" ]]; then
  echo "partial" > "\$out"
  exit 22
fi
printf 'mock-toolkit-content\n' > "\$out"
EOF
chmod +x "${MOCK_DL_BIN}/curl"
DL_DIR="${TMPDIR_TEST}/downloads"
PATH="${MOCK_DL_BIN}:${PATH}" "$VMCTL" download toolkit "$DL_DIR" >/dev/null
EXPECTED_FILE="${DL_DIR}/ratan-os-1.4.1-scripts.zip"
[[ -f "$EXPECTED_FILE" ]] || { echo "FAIL: toolkit file missing" >&2; exit 1; }
for req_arg in "--proto" "=https" "--proto-redir" "--tlsv1.2" "--connect-timeout" "15" "--max-redirs" "5" "--fail" "--location" "--show-error" "--retry" "3" "v1.4.1/ratan-os-1.4.1-scripts.zip"; do
  grep -Fq -- "$req_arg" "$CURL_LOG" || { echo "FAIL: curl missing arg '$req_arg'" >&2; exit 1; }
done

FAIL_DL_DIR="${TMPDIR_TEST}/downloads_fail"
if MOCK_CURL_FAIL=1 PATH="${MOCK_DL_BIN}:${PATH}" "$VMCTL" download toolkit "$FAIL_DL_DIR" >/dev/null 2>&1; then
  echo "FAIL: download should fail when curl fails" >&2
  exit 1
fi
[[ ! -e "${FAIL_DL_DIR}/ratan-os-1.4.1-scripts.zip.part" ]] || { echo "FAIL: .part file was not cleaned up" >&2; exit 1; }
[[ ! -e "${FAIL_DL_DIR}/ratan-os-1.4.1-scripts.zip" ]] || { echo "FAIL: dest file created on curl failure" >&2; exit 1; }

MISMATCH_DL_DIR="${TMPDIR_TEST}/downloads_mismatch"
if PATH="${MOCK_DL_BIN}:${PATH}" "$VMCTL" download toolkit "$MISMATCH_DL_DIR" --sha256 "$BAD_HASH" >/dev/null 2>&1; then
  echo "FAIL: download should fail on checksum mismatch" >&2
  exit 1
fi
[[ ! -e "${MISMATCH_DL_DIR}/ratan-os-1.4.1-scripts.zip" ]] || { echo "FAIL: mismatched file was not deleted" >&2; exit 1; }
[[ ! -e "${MISMATCH_DL_DIR}/ratan-os-1.4.1-scripts.zip.part" ]] || { echo "FAIL: mismatched .part file was not deleted" >&2; exit 1; }

TOOLKIT_SUM="$(printf 'mock-toolkit-content\n' | sha256sum | awk '{print $1}')"
DL_MANIFEST="${TMPDIR_TEST}/DL_SHA256SUMS.txt"
printf '%s  ratan-os-1.4.1-scripts.zip\n' "$TOOLKIT_SUM" > "$DL_MANIFEST"
MATCH_DL_DIR="${TMPDIR_TEST}/downloads_match"
DL_MAN_OUT="$(PATH="${MOCK_DL_BIN}:${PATH}" "$VMCTL" download toolkit "$MATCH_DL_DIR" --manifest "$DL_MANIFEST")"
grep -q "SHA-256:" <<< "$DL_MAN_OUT"
[[ -f "${MATCH_DL_DIR}/ratan-os-1.4.1-scripts.zip" ]] || { echo "FAIL: manifest-verified download missing" >&2; exit 1; }

echo "10. cmd_check_iso synthetic Joliet (%/@, %/C, %/E) & error cases..."
python3 - "$VMCTL" "$TMPDIR_TEST" <<'PY'
import os, struct, subprocess, sys

vmctl, tmp = sys.argv[1], sys.argv[2]

def make_iso(path, escape=None, extra_svd=False, terminate=True, truncate=False):
    pvd = bytearray(2048)
    pvd[0] = 1
    pvd[1:6] = b"CD001"
    pvd[40:72] = b"JOLIET_TEST".ljust(32, b" ")
    descs = [pvd]
    if extra_svd:
        other = bytearray(2048)
        other[0] = 2
        other[1:6] = b"CD001"
        other[88:91] = b"   "
        descs.append(other)
    if escape is not None:
        svd = bytearray(2048)
        svd[0] = 2
        svd[1:6] = b"CD001"
        svd[88:91] = escape
        descs.append(svd)
    if terminate:
        term = bytearray(2048)
        term[0] = 255
        term[1:6] = b"CD001"
        descs.append(term)
    sectors = 16 + len(descs)
    struct.pack_into("<I", pvd, 80, sectors)
    with open(path, "wb") as fh:
        fh.write(b"\x00" * (16 * 2048))
        for d in descs:
            fh.write(d)
        if truncate:
            fh.truncate(16 * 2048 + 512)

for idx, esc in enumerate((b"%/@", b"%/C", b"%/E")):
    p = os.path.join(tmp, f"joliet_{idx}.iso")
    make_iso(p, escape=esc, extra_svd=True)
    r = subprocess.run([vmctl, "check-iso", p], capture_output=True, text=True)
    assert r.returncode == 0, f"escape {esc} failed: {r.stderr}"
    assert "joliet=True" in r.stdout and "size_match=True" in r.stdout, r.stdout

p_no = os.path.join(tmp, "plain.iso")
make_iso(p_no, escape=None)
r = subprocess.run([vmctl, "check-iso", p_no], capture_output=True, text=True)
assert r.returncode == 0 and "joliet=False" in r.stdout, r.stdout

p_noterm = os.path.join(tmp, "noterm.iso")
make_iso(p_noterm, escape=b"%/E", terminate=False)
r = subprocess.run([vmctl, "check-iso", p_noterm], capture_output=True, text=True)
assert r.returncode != 0, "expected failure without terminator"

p_trunc = os.path.join(tmp, "trunc.iso")
make_iso(p_trunc, escape=b"%/E", truncate=True)
r = subprocess.run([vmctl, "check-iso", p_trunc], capture_output=True, text=True)
assert r.returncode != 0, "expected failure for truncated ISO"

print("ISO checks OK (Joliet %/@, %/C, %/E + plain + corrupt)")
PY

echo "11. cmd_start loopback bindings, cmd_stop cmdline safety, cmd_ssh..."
MOCK_VM_BIN="${TMPDIR_TEST}/mock_vm_bin"
mkdir -p "$MOCK_VM_BIN"
QEMU_ARGS_LOG="${TMPDIR_TEST}/qemu_args.log"
WS_ARGS_LOG="${TMPDIR_TEST}/ws_args.log"
SSH_ARGS_LOG="${TMPDIR_TEST}/ssh_args.log"

cat > "${MOCK_VM_BIN}/qemu-img" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "create" && -n "${4:-}" ]]; then
  touch "$4"
fi
EOF
cat > "${MOCK_VM_BIN}/qemu-system-x86_64" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "${QEMU_ARGS_LOG}"
pidfile=""
while [[ \$# -gt 0 ]]; do
  if [[ "\$1" == "-pidfile" ]]; then
    pidfile="\$2"
    shift 2
  else
    shift
  fi
done
# Spawn a real sleeper tagged qemu in argv so cmdline checks work
bash -c 'exec -a qemu-system-x86_64 sleep 60' >/dev/null 2>&1 &
echo \$! > "\$pidfile"
EOF
cat > "${MOCK_VM_BIN}/websockify" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "${WS_ARGS_LOG}"
exec -a websockify sleep 60
EOF
cat > "${MOCK_VM_BIN}/ssh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "${SSH_ARGS_LOG}"
EOF
chmod +x "${MOCK_VM_BIN}/qemu-img" "${MOCK_VM_BIN}/qemu-system-x86_64" "${MOCK_VM_BIN}/websockify" "${MOCK_VM_BIN}/ssh"

START_VM_DIR="${TMPDIR_TEST}/start_vm"
PATH="${MOCK_VM_BIN}:${PATH}" RATAN_VM_DIR="$START_VM_DIR" "$VMCTL" start iso "$SYNTH_ISO" >/dev/null
sleep 0.2
QEMU_PID="$(cat "${START_VM_DIR}/qemu.pid")"
WS_PID="$(cat "${START_VM_DIR}/novnc.pid")"
MOCK_PIDS+=("$QEMU_PID" "$WS_PID")
grep -Fq "127.0.0.1:0" "$QEMU_ARGS_LOG"
grep -Fq "hostfwd=tcp:127.0.0.1:2222-:22,hostfwd=tcp:127.0.0.1:8000-:8000" "$QEMU_ARGS_LOG"
grep -Fq "127.0.0.1:6080" "$WS_ARGS_LOG"
grep -Fq "127.0.0.1:5900" "$WS_ARGS_LOG"
[[ "$(stat -c '%a' "$START_VM_DIR")" == "700" ]] || { echo "FAIL: VM_DIR mode not 700" >&2; exit 1; }
[[ -f "${START_VM_DIR}/ratan-disk.qcow2" ]] || { echo "FAIL: disk image not created in START_VM_DIR" >&2; exit 1; }
[[ "$(stat -c '%a' "${START_VM_DIR}/ratan-disk.qcow2")" == "600" ]] || { echo "FAIL: disk image mode not 600" >&2; exit 1; }
[[ "$WS_PID" =~ ^[0-9]+$ ]] && kill -0 "$WS_PID"
RATAN_VM_DIR="$START_VM_DIR" "$VMCTL" stop >/dev/null
[[ ! -e "${START_VM_DIR}/qemu.pid" && ! -e "${START_VM_DIR}/novnc.pid" ]] || { echo "FAIL: PID files not removed on stop" >&2; exit 1; }
! kill -0 "$QEMU_PID" 2>/dev/null || { echo "FAIL: QEMU PID $QEMU_PID still alive after stop" >&2; exit 1; }
! kill -0 "$WS_PID" 2>/dev/null || { echo "FAIL: websockify PID $WS_PID still alive after stop" >&2; exit 1; }

# Non-loopback warning test
PATH="${MOCK_VM_BIN}:${PATH}" RATAN_VM_DIR="$START_VM_DIR" RATAN_VM_BIND_HOST="0.0.0.0" \
  "$VMCTL" start iso "$SYNTH_ISO" >"${TMPDIR_TEST}/start_out.txt" 2>"${TMPDIR_TEST}/start_err.txt"
grep -q "WARNING:.*non-loopback" "${TMPDIR_TEST}/start_err.txt"
grep -Fq "127.0.0.1:5900" "$WS_ARGS_LOG"
QEMU_PID2="$(cat "${START_VM_DIR}/qemu.pid")"
WS_PID2="$(cat "${START_VM_DIR}/novnc.pid")"
MOCK_PIDS+=("$QEMU_PID2" "$WS_PID2")
RATAN_VM_DIR="$START_VM_DIR" "$VMCTL" stop >/dev/null
! kill -0 "$QEMU_PID2" 2>/dev/null || { echo "FAIL: QEMU PID2 still alive after stop" >&2; exit 1; }
! kill -0 "$WS_PID2" 2>/dev/null || { echo "FAIL: websockify PID2 still alive after stop" >&2; exit 1; }

# cmd_stop must NOT kill unrelated PID
sleep 60 &
UNREL_PID=$!
MOCK_PIDS+=("$UNREL_PID")
echo "$UNREL_PID" > "${START_VM_DIR}/qemu.pid"
echo "not-a-pid" > "${START_VM_DIR}/novnc.pid"
RATAN_VM_DIR="$START_VM_DIR" "$VMCTL" stop >/dev/null 2>&1
kill -0 "$UNREL_PID" || { echo "FAIL: cmd_stop killed unrelated process!" >&2; exit 1; }
[[ ! -e "${START_VM_DIR}/qemu.pid" && ! -e "${START_VM_DIR}/novnc.pid" ]]
kill -KILL "$UNREL_PID" 2>/dev/null || true
wait "$UNREL_PID" 2>/dev/null || true

# cmd_ssh checks
if PATH="${MOCK_VM_BIN}:${PATH}" RATAN_VM_DIR="$START_VM_DIR" RATAN_SSH_STRICT="no" "$VMCTL" ssh whoami >/dev/null 2>&1; then
  echo "FAIL: cmd_ssh should reject RATAN_SSH_STRICT=no" >&2
  exit 1
fi
if PATH="${MOCK_VM_BIN}:${PATH}" RATAN_VM_DIR="$START_VM_DIR" RATAN_SSH_USER="bad@user" "$VMCTL" ssh whoami >/dev/null 2>&1; then
  echo "FAIL: cmd_ssh should reject invalid RATAN_SSH_USER" >&2
  exit 1
fi
PATH="${MOCK_VM_BIN}:${PATH}" RATAN_VM_DIR="$START_VM_DIR" RATAN_SSH_USER="labuser" RATAN_SSH_STRICT="yes" "$VMCTL" ssh whoami
grep -Fq "StrictHostKeyChecking=yes" "$SSH_ARGS_LOG"
grep -Fq "UserKnownHostsFile=${START_VM_DIR}/known_hosts" "$SSH_ARGS_LOG"
grep -Fq "IdentitiesOnly=yes" "$SSH_ARGS_LOG"
grep -Fq "labuser@127.0.0.1" "$SSH_ARGS_LOG"
grep -Fxq -- "--" "$SSH_ARGS_LOG"

# v2.7.0 upstream commands
prof_out="$("$VMCTL" hardening-profile)"
grep -Fq "sandbox" <<< "$prof_out"
triage_out="$("$VMCTL" triage 9.2 42 kev)"
python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert d["priority"]=="P0-Immediate" and d["eu_cra_24h"] is True' "$triage_out"
printf '{"bomFormat":"CycloneDX","specVersion":"1.7","components":[{"name":"X25519MLKEM768"}]}\n' > "${TMPDIR_TEST}/cbom17.json"
sbom_out="$("$VMCTL" verify-sbom "${TMPDIR_TEST}/cbom17.json")"
python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert d["ok"] and d["specVersion"]=="1.7" and d["pqc_components"]==1' "$sbom_out"
hc_pqc="$("$VMCTL" harden-check --json)"
python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert "FIPS 205 SLH-DSA" in d["pqc_standards"]' "$hc_pqc"

echo "ratan-os-vm tests PASSED."

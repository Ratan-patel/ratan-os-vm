# Ratan OS VM — Cloud Pentesting Machine

Codespaces- and Devcontainer-ready **QEMU + noVNC** cloud virtual machine launcher for authorized security labs, defensive testing, and RatanSec OS / Ratan OS (`v1.7.0`) testing.

## Features (v2.7.0)

- **`vmctl` CLI manager** (`bin/vmctl`) — `start`, `stop`, `status`, `doctor`, `snapshot`, `verify`, `harden-check`, `releases`, `checksums`, `portcheck`, `info`, `env`, `check-iso`, `download`, `ssh`, `logs`
- **Auto-accelerated QEMU** — detects `/dev/kvm` automatically and falls back cleanly to `tcg`
- **Loopback-by-default bindings** — VNC, noVNC, Cockpit, and SSH bind to `127.0.0.1` (`RATAN_VM_BIND_HOST`) with explicit warning on non-loopback overrides
- **Boot modes**:
  - `vmctl start alpine` — fast ~60 MB Alpine Linux v3.21 boot via official CDN
  - `vmctl start ratansec` — downloads & boots the official RatanSec OS `qcow2` release image
  - `vmctl start iso /path/to/image.iso` — boots any verified local/reconstructed Ratan OS ISO
- **Pre-wired & configurable port forwarding** — noVNC desktop (`RATAN_NOVNC_PORT=6080`), RatanSec Cockpit (`RATAN_COCKPIT_PORT=8000`), and VM SSH (`RATAN_SSH_PORT=2222`)

## Quick Start

```bash
bash .devcontainer/setup.sh
vmctl harden-check --strict
vmctl start alpine
vmctl status
```

Set `RATAN_AUTO_START=1` before running `.devcontainer/setup.sh` if you want Alpine to start automatically during setup.

Or launch RatanSec OS directly:
```bash
vmctl stop
vmctl start ratansec
```

> ⚠️ **Authorized testing only.** Operate security tools exclusively against labs, CTFs, owned systems, or written-authorized targets.

Maintained by **[Ratan Kumar Patel](https://ratan-patel.github.io/)** — Ethical Hacker, AI Red Team Lead & Dark Web Researcher (CEH v12 · [**Swastik Equator**](https://swastik-equator.vercel.app/)).

Learn hands-on with this tool at **[RatanSec Academy](https://ratan-patel.github.io/academy.html)** — [Master’s RS-MS 600](https://ratan-patel.github.io/masters-curriculum.html) · [Research Fellowship](https://ratan-patel.github.io/research-curriculum.html) · [Theory Library](https://ratan-patel.github.io/theory.html).

## v2.7.0 Security Upgrades
- Deferred `VM_DIR` creation into mutating commands only (`umask 077`, `install -d -m 0700`) so read-only commands (`help`, `version`, `env`, `releases`, `checksums`, `portcheck`, `info`, `check-iso`, `harden-check`) leave no side effects.
- Hardened `validate_https_url()` against SSRF bypasses (empty host, integer/hex/octal/shorthand IPv4, `metadata.goog`/`metadata`, `*.localhost`/`localhost.localdomain`, `100.64.0.0/10`, `100.100.100.200`, multicast/TEST-NET/benchmarking, `::ffff:0:0:0/96`, `64:ff9b::/96`, `2002::/16`, `fec0::/10`, `ff00::/8`, and non-global IPs).
- Unified `download_file()` helper across `fetch_alpine`, `fetch_ratansec`, and `cmd_download` with strict HTTPS/TLS 1.2/redirect flags, `.part` cleanup via trap, `--sha256` & `--manifest` verification (deletes file on mismatch), `toolkit` v1.4.1 target, and `ratan-os-vm` v2.4.0 manifest listing.
- Hardened port/bind validation, `cmd_env` (`printf '%q'`, `RATAN_VM_RAM`/`CPUS`, `RATAN_VM_BIND_HOST`), `cmd_stop` (numeric PID + `/proc/<pid>/cmdline` match + `SIGTERM` 5s poll + `SIGKILL` fallback), exact websockify `$!` PID capture, `cmd_snapshot` guards, `cmd_ssh` strict host-key/user/loopback/`known_hosts` isolation, case-insensitive 64-hex & `--manifest` `cmd_verify`, and full Joliet SVD loop (`%/@`, `%/C`, `%/E`) in `cmd_check_iso`.
- Upgraded `vmctl harden-check [--json|--sarif] [--strict]` with bitwise `mode & 0o077` permission checks, separated FIPS 203 `mlkem` vs OpenSSH 9.6 `sntrup761` PQC checks + `ssh -G localhost` inspection, `BIND_HOST`/`RATAN_SSH_STRICT`/running-VM `accel`/unverified image checks, CIS/MITRE ATT&CK findings, grade, and SARIF 2.1.0 output.
- Hardened Android Hub (`MainActivity.kt`, `AndroidManifest.xml`, `assets/web/index.html`) and expanded CI (`.github/workflows/ci.yml`) with `shellcheck`, JSON, XML, and extracted JS `node --check`.

## v2.6.0 Security Upgrades
- Added `validate_https_url()` guard (HTTPS-only, blocks metadata/private/embedded creds) on downloads.
- Upgraded `vmctl harden-check --json` with numeric `hardening_score`, `running_as_root`, `vm_dir_mode`, `disk_mode`, and PQC SSH KEX checks.
- Safer SSH defaults (`StrictHostKeyChecking=accept-new`, `IdentitiesOnly=yes`, override via `RATAN_SSH_STRICT`).
- Fixed `pipefail` + `grep -q` test reliability bug and added GitHub Actions CI (`.github/workflows/ci.yml`).

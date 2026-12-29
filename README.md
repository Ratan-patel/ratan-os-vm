# Ratan OS VM — Cloud Pentesting Machine

Codespaces- and Devcontainer-ready **QEMU + noVNC** cloud virtual machine launcher for authorized security labs, defensive testing, and RatanSec OS / Ratan OS (`v1.7.0`) testing.

## Features (v3.0.0 — Unified All-in-One Workstation)

- **`vmctl` CLI manager** (`bin/vmctl`) — `start`, `stop`, `status`, `doctor`, `snapshot`, `verify`, `harden-check`, `releases`, `checksums`, `portcheck`, `info`, `env`, `check-iso`, `download`, `ssh`, `logs`
- **Auto-accelerated QEMU** — detects `/dev/kvm` automatically and falls back cleanly to `tcg`
- **Loopback-by-default bindings** — VNC, noVNC, Cockpit, and SSH bind to `127.0.0.1` (`RATAN_VM_BIND_HOST`) with explicit warning on non-loopback overrides
- **Boot modes**:
  - `vmctl start alpine` — fast ~60 MB Alpine Linux v3.21 boot via official CDN
  - `vmctl start ratansec` — downloads & boots the official RatanSec OS `qcow2` release image
  - `vmctl start iso /path/to/image.iso` — boots any verified local/reconstructed Ratan OS ISO
- **Pre-wired & configurable port forwarding** — noVNC desktop (`RATAN_NOVNC_PORT=6080`), RatanSec Cockpit (`RATAN_COCKPIT_PORT=8000`), and VM SSH (`RATAN_SSH_PORT=2222`)

## ☁️ One-Click Cloud VM (GitHub Codespaces — No Password)

Launch the turnkey **4-core / 16 GB / 32 GB** cloud lab with **Ratan OS Lite GUI 7.3 ISO** (SHA-256 verified), **Ratan OS Toolkit v1.4.1**, **noVNC Desktop (`:6080`)**, and the **passwordless VM Command Center (`:8090`)**:

- PR branch (`feat/cybersec-v2.7`): https://codespaces.new/Ratan-patel/ratan-os-vm/tree/feat/cybersec-v2.7
- Main branch (after PR merge): https://codespaces.new/Ratan-patel/ratan-os-vm/tree/main

| Port | Service | Auth |
|------|---------|------|
| `8090` | **Unified Workstation Command Center** (`bin/vm-cockpit.py` v3.0.0) | Direct Login on `127.0.0.1` |
| `8080` | **Operation Vajra v2.11.0 Web UI** (60 tools, Free Auto AI) | Direct Login (`VAJRA_TOKEN=""`) |
| `8000` | **RatanSec OS v2.7.0 Dashboard** (Free Auto AI) | Direct Login (`APP_PASSWORD=""`) |
| `6080` | **Ratan OS Lite GUI 7.3 Desktop** (QEMU **8 GB RAM** + noVNC) | Loopback `127.0.0.1` |
| `8001` | Guest VM Cockpit forward (`guest :8000 -> host :8001`) | Guest VM |
| `2222` | Guest VM SSH forward | SSH key / `RATAN_SSH_STRICT` |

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

## v3.0.0 Unified All-in-One Cloud Workstation
- Combined **Ratan OS Lite GUI 7.3 VM (`:6080`, 8 GB RAM)**, **Operation Vajra v2.11.0 (`:8080`, 60 tools)**, **RatanSec OS v2.7.0 (`:8000`)**, **SuperAgent v2.7**, **RATAN CLI v2.8**, and **Workstation Command Center (`:8090`)** into **one single 4-core / 16 GB GitHub Codespace** with **zero passwords** on private loopback `127.0.0.1`.
- Moved guest QEMU Cockpit forward from `:8000` to `:8001` to eliminate host port collisions with RatanSec OS.
- Added live service health probing (`vajra` + `ratansec` + `desktop`), smart Codespace URL mapping, and safe `POST /api/suite/restart` to `bin/vm-cockpit.py` v3.0.0.
- Installed global CLI shims in `/usr/local/bin`: `ratan-workstation`, `vmctl`, `ratan-vm-cockpit`, `ratan-vm-desktop`, `vajra`, `ratan-agent`, `superagent`.

## v2.8.0 Upgrades
- Added zero-dependency **`bin/vm-cockpit.py`** (`/usr/local/bin/ratan-vm-cockpit`, port `8090`) — passwordless direct login on private loopback `127.0.0.1`, Host/Origin CSRF checks, strict CSP/`nosniff`/`DENY`, `shell=False` fixed argv execution, live QEMU telemetry, boot mode switcher, snapshots, `harden-check` + SARIF 2.1.0 download, CVSS v4.0 + EPSS v4 + CISA KEV triage, and CycloneDX 1.6/1.7 & OpenVEX verifier.
- Upgraded `.devcontainer/devcontainer.json`, `setup.sh`, and `start-desktop.sh` to avoid colliding with QEMU's guest Cockpit forward (`8000`) while auto-booting both Command Center (`8090`) and noVNC Desktop (`6080`).
- Added explicit warning in `vmctl` about `ratansec-os-image-v1.0.0` stale `SHA256SUMS.txt` and pinned `Ratan-OS-Lite-GUI-7.3-amd64.iso` (`687c763c7c139d6a9a8d6c86d24a241763eb9dcb1e75efc91ac16400116551f7`) as the verified desktop default.
- Expanded CI (`.github/workflows/ci.yml`) with `start-desktop.sh` shellcheck plus `vm-cockpit.py` compile and live HTTP smoke test.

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

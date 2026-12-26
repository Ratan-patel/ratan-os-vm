# Ratan OS VM — Cloud Pentesting Machine

Codespaces- and Devcontainer-ready **QEMU + noVNC** cloud virtual machine launcher for authorized security labs, defensive testing, and RatanSec OS / Ratan OS testing.

## Features (v2.0)

- **`vmctl` CLI manager** (`bin/vmctl`) — `start`, `stop`, `status`, `doctor`, `snapshot`, `verify`, `ssh`, `logs`
- **Auto-accelerated QEMU** — detects `/dev/kvm` automatically and falls back cleanly to `tcg`
- **Dual boot modes**:
  - `vmctl start alpine` — fast ~60 MB Alpine Linux v3.21 boot via official CDN
  - `vmctl start ratansec` — downloads & boots the official RatanSec OS `qcow2` release image
  - `vmctl start iso /path/to/image.iso` — boots any verified local/reconstructed Ratan OS ISO
- **Pre-wired & configurable port forwarding** — noVNC desktop (`RATAN_NOVNC_PORT=6080`), RatanSec Cockpit (`RATAN_COCKPIT_PORT=8000`), and VM SSH (`RATAN_SSH_PORT=2222`)

## Quick Start

```bash
bash .devcontainer/setup.sh
vmctl status
```

Or launch RatanSec OS directly:
```bash
vmctl stop
vmctl start ratansec
```

> ⚠️ **Authorized testing only.** Operate security tools exclusively against labs, CTFs, owned systems, or written-authorized targets.

Maintained by **[Ratan Kumar Patel](https://ratan-patel.github.io/)** — Ethical Hacker, AI Red Team Lead & Dark Web Researcher (CEH v12 · [**Swastik Equator**](https://swastik-equator.vercel.app/)).

Learn hands-on with this tool at **[RatanSec Academy](https://ratan-patel.github.io/academy.html)** — [Master’s RS-MS 600](https://ratan-patel.github.io/masters-curriculum.html) · [Research Fellowship](https://ratan-patel.github.io/research-curriculum.html) · [Theory Library](https://ratan-patel.github.io/theory.html).

## v2.6.0 Security Upgrades
- Added `validate_https_url()` guard (HTTPS-only, blocks metadata/private/embedded creds) on downloads.
- Upgraded `vmctl harden-check --json` with numeric `hardening_score`, `running_as_root`, `vm_dir_mode`, `disk_mode`, and PQC SSH KEX checks.
- Safer SSH defaults (`StrictHostKeyChecking=accept-new`, `IdentitiesOnly=yes`, override via `RATAN_SSH_STRICT`).
- Fixed `pipefail` + `grep -q` test reliability bug and added GitHub Actions CI (`.github/workflows/ci.yml`).

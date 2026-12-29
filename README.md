# Ratan OS VM — Cloud Pentesting Machine (v2.8.0)

Codespaces- and Devcontainer-ready **QEMU + noVNC** cloud virtual machine launcher for authorized security labs, defensive testing, and RatanSec OS / Ratan OS testing.

## v2.9.0 — 2026 AI-Native & Hardened Workstation Upgrades
- **`vmctl mlbom`**: Generates **CycloneDX v1.7 AI/ML-BOM + CBOM** (`specVersion: "1.7"`, FIPS 203/204/205 PQC levels, local LLM/red-team/supply-chain binary inventory, `OWASP ASI01-ASI10` & `MCP 2026-07-28` metadata).
- **`vmctl ai-tools [--json]`**: Audits 20 modern tools across AI Red-Teaming (**Garak**, **Promptfoo**, **PyRIT**, **DeepTeam**), SAST/Supply-Chain (**OpenGrep**, **Syft**, **Grype**, **OSV-Scanner**, **Cosign**, **SLSA v1.2 `slsa-verifier`**), Isolation/eBPF (**`bubblewrap`**, **Tetragon**, **Falco**), and Local AI (**Ollama**, **`llama-cli`**).
- **`vmctl mcp-audit <file>`**: Offline comment-stripped, negation-aware auditor for **`MCP 2026-07-28`** (stateless core, `tasks/get`+`tasks/update` vs legacy `tasks/result`, OAuth 2.1 RFC 9728/8707/9207, Origin guard, token passthrough, tool poisoning) + **`OWASP Agentic Top 10 (2026) ASI01–ASI10`**.
- **`vm-cockpit.py` v2.9.0 (`:8090`, direct login on `127.0.0.1`)**: Added **VM Escape & Auto-Size Guard** (`/api/escape-check`, `/api/profile`), **2026 Arsenal & ML-BOM 1.7 download** (`/api/ai-tools`, `/api/mlbom`), **Agentic/MCP Auditor** (`/api/agentic-audit`), and **Built-In Free AI Copilot** (`/api/ai-ask` via keyless Gemini backend with Python-side **OWASP ASI03 secret redaction**).
- **`.devcontainer/setup.sh`**: Pre-installs **`bubblewrap` (`bwrap`)** and `python3-venv`, plus optional `--with-ai-tools` arsenal check.

## Auto-Sized Codespaces Profiles (4 GB / 8 GB / 16 GB+)

`vmctl` automatically detects host RAM & CPU count from `/proc/meminfo` and `nproc` so the same Codespace config never OOM-crashes on a 4 GB free tier and scales up cleanly on 16 GB+ machines:

| Host Machine | Profile | Alpine / ISO RAM | RatanSec OS RAM | vCPUs |
|---|---|---|---|---|
| **2-core / 4 GB** (free tier) | `4gb-lite` | `2048M` | `2048M` | `2` |
| **2–4 core / 8 GB** (standard) | `8gb-standard` | `3072M` | `4096M` | `min(host, 4)` |
| **4+ core / 16 GB+** (pro) | `16gb-pro` | `6144M` | `8192M` | `min(host, 4)` |

Override anytime via `RATAN_VM_RAM=4096M RATAN_VM_CPUS=4 vmctl start ratansec`.

## Dedicated 16 GB Pro Codespace Profile

Click **`Code → Codespaces → … → New with options… → Dev container configuration → Ratan OS 16GB Pro VM`** (`.devcontainer/pro-16gb/devcontainer.json`):
- **4 CPUs · 16 GB RAM · 32 GB Storage** — boots **RatanSec OS (`ratansec`)** with **`8192M` RAM / `4` vCPU / QEMU Sandbox ON**, leaving **8 GB headroom** for VS Code, **VM Command Center (`8090`)**, **noVNC (`6080`)**, and companion CLI/Vajra tools.
- All forwarded ports (`8090`, `6080`, `8000`, `2222`) remain **`private`**.

## Features (v2.8.1)

- **`vmctl` CLI manager** (`bin/vmctl`) — `start`, `stop`, `status`, `profile`, `doctor`, `snapshot`, `verify`, `measure`, `ssh`, `logs`, `sbom`, `vex`, `verify-sbom`, `sandbox`, `isolate`, `encrypt`, `provision`, `triage`, `escape-check`, `audit`, `memdump`
- **Hardened Codespaces defaults** — `visibility: "private"` on all forwarded ports (`6080` noVNC, `8000` Cockpit, `2222` SSH), VNC bound to `127.0.0.1:0`, hostfwd bound to `127.0.0.1`, `chmod 700` VM dir, `chmod 600` disks/secrets/env, `HTTPS`-only SSRF-guarded downloads
- **Persistent security toggles** — `vmctl sandbox on|off` and `vmctl isolate on|off` persist in `${RATAN_VM_DIR}/runtime.env`
- **Zero-crash encrypted qcow2 & attestation** — `vmctl encrypt setup` reads passphrases silently (no stdout echo, `chmod 600` descriptor); `vmctl verify` / `vmctl start` log SHA-256 measurements
- **Companion AI Suite Codespace** — For RatanSec Super Agent v2.7 (158 tools), Operation Vajra v2.11 (60 tools), RATAN CLI v2.8 & Ratan AI v2.4, open **[Ratan-patel.github.io](https://github.com/Ratan-patel/Ratan-patel.github.io)** in Codespaces

## Quick Start

```bash
bash .devcontainer/setup.sh
vmctl profile
vmctl status
vmctl harden-check
```

Switch to RatanSec OS:
```bash
vmctl stop
vmctl start ratansec
```

> ⚠️ **Authorized testing only.** Operate security tools exclusively against labs, CTFs, owned systems, or written-authorized targets.

Maintained by **[Ratan Kumar Patel](https://ratan-patel.github.io/)** — Founder @ [**Swastik Equator**](https://swastik-equator.vercel.app/) · [RatanSec Academy](https://ratan-patel.github.io/academy.html).
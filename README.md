# Ratan OS VM — Cloud Pentesting Machine (v3.0.0)

Codespaces- and Devcontainer-ready **QEMU + noVNC** cloud virtual machine launcher for authorized security labs, defensive testing, and RatanSec OS / Ratan OS testing.

> Cloud Workstations Portal: **[ratan-patel.github.io/workstations.html](https://ratan-patel.github.io/workstations.html)**

## v3.0.0 — Late-2026 Cybersecurity & AI Standards (Zero External Deps)
- **`vmctl a2a-audit <agent-card.json> [--json|--sarif]`**: **Linux Foundation Agent2Agent (A2A) v1.0.0** Agent Card security auditor — validates all 8 required fields (`name`, `description`, `supportedInterfaces`, `version`, `capabilities`, `defaultInputModes`, `defaultOutputModes`, `skills`), enforces HTTPS-only endpoints, blocks private/loopback/metadata/obfuscated-IP SSRF URLs, checks `securitySchemes`/`securityRequirements` and JWS `signatures[]`, scans `skills[]` for prompt injection, tool poisoning, hidden Unicode, and exposed secrets (redacted), and outputs human summary, JSON, or SARIF 2.1.0.
- **`vmctl sbom-cisa <sbom.json> [--json|--sarif]`**: **CISA July 29, 2026 Minimum Elements for SBOM** (17 data fields + 6 practices) validator for **CycloneDX `1.7`** (ECMA-424 2nd Ed — emitted BOMs stay strictly `specVersion: "1.7"`, flagging unratified draft `2.0`) and **SPDX `3.0.1`**. Checks identifiers/`purl`, hashes/algorithms, transitive dependency depth, author/supplier/producer, tool details, generation context/timestamp, flags deprecated **SWID**, detects `vulnerabilities`/OpenVEX statements, and warns on **Dependency-Track v4 EOL (Dec 2026)** vs **v5.2+**.
- **`vmctl llm2026-check [path] [--json|--sarif]`**: **OWASP GenAI LLM Top 10 2026 v1.0** (Aug 3, 2026) static readiness scanner covering `LLM01:2026`–`LLM10:2026` (including **`LLM08:2026` Hidden Context Exposure**, **`LLM09:2026` Vector and Embedding Weaknesses**, **`LLM10:2026` Improper Output Handling**) + **OWASP MCP Top 10** (`MCP01`–`MCP10`) note + **NIST PQC roadmap** (`FIPS 203` ML-KEM, `FIPS 204` ML-DSA, `FIPS 205` SLH-DSA, draft `FIPS 206` FN-DSA, Round-4 backup `HQC`).
- **`vm-cockpit.py` v3.0.0 (`:8090`, 13 cards, direct loopback login on `127.0.0.1`)**: Added **Card 11** (`POST /api/a2a-audit`), **Card 12** (`POST /api/sbom-cisa`), and **Card 13** (`GET`/`POST /api/llm2026-check`) while keeping loopback-only no-password binding, `SECURITY_HEADERS`, and **ASI03** secret redaction. Also fixed the v2.9.0 JS listener nesting bug so all controls bind immediately on page load.
- **`.devcontainer/devcontainer.json` & `setup.sh`**: Updated label and setup banner to **`v3.0.0`** (keeping `hostRequirements.memory: "4gb"` and `visibility: "private"` on all ports).

## v2.9.0 — 2026 AI-Native & Hardened Workstation Stack
- **`vmctl mlbom`**: Generates **CycloneDX v1.7 AI/ML-BOM + CBOM** (`specVersion: "1.7"`, FIPS 203/204/205 PQC levels, local LLM/red-team/supply-chain binary inventory, `OWASP ASI01-ASI10` & `MCP 2026-07-28` metadata).
- **`vmctl ai-tools [--json]`**: Audits **20** modern tools across AI Red-Teaming (**Garak**, **Promptfoo**, **PyRIT**, **DeepTeam**), SAST/Supply-Chain (**OpenGrep**, **Syft**, **Grype**, **OSV-Scanner**, **Cosign**, **SLSA v1.2 `slsa-verifier`**), Isolation/eBPF (**`bubblewrap`**, **Tetragon**, **Falco**), Local AI (**Ollama**, **`llama-cli`**), and VM/SecOps (**QEMU**, **Nmap**, **Nuclei**, **sslscan**, **ShellCheck**).
- **`vmctl mcp-audit <file>`**: Offline comment-stripped, negation-aware auditor for **`MCP 2026-07-28`** (stateless core, `tasks/get`+`tasks/update` vs legacy `tasks/result`, OAuth 2.1 RFC 9728/8707/9207, Origin guard, token passthrough, tool poisoning) + **`OWASP Agentic Top 10 (2026) ASI01–ASI10`**.
- **`vm-cockpit.py` (`:8090`, direct login on `127.0.0.1`)**: Includes **VM Escape & Auto-Size Guard** (`/api/escape-check`, `/api/profile`), **2026 Arsenal & ML-BOM 1.7 download** (`/api/ai-tools`, `/api/mlbom`), **Agentic/MCP Auditor** (`/api/agentic-audit`), and **Built-In Free AI Copilot** (`/api/ai-ask` via keyless Gemini backend with Python-side **OWASP ASI03 secret redaction**).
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

## Features (v3.0.0 — 38 `vmctl` Commands)

- **`vmctl` CLI manager** (`bin/vmctl`) — `start`, `stop`, `status`, `profile`, `doctor`, `snapshot`, `verify`, `releases`, `checksums`, `portcheck`, `harden-check`, `hardening-profile`, `verify-sbom`, `sbom-cisa`, `a2a-audit`, `llm2026-check`, `mlbom`, `ai-tools`, `mcp-audit`, `sbom`, `vex`, `sandbox`, `isolate`, `encrypt`, `provision`, `triage`, `info`, `env`, `check-iso`, `download`, `ssh`, `logs`, `memdump`, `escape-check`, `audit`, `measure`, `version`, `help`
- **Hardened Codespaces defaults** — `visibility: "private"` on all forwarded ports (`8090` Command Center, `6080` noVNC, `8000` Cockpit, `2222` SSH), VNC bound to `127.0.0.1:0`, hostfwd bound to `127.0.0.1`, `chmod 700` VM dir, `chmod 600` disks/secrets/env, `HTTPS`-only SSRF-guarded downloads
- **Persistent security toggles** — `vmctl sandbox on|off` and `vmctl isolate on|off` persist in `${RATAN_VM_DIR}/runtime.env`
- **Zero-crash encrypted qcow2 & attestation** — `vmctl encrypt setup` reads passphrases silently (no stdout echo, `chmod 600` descriptor); `vmctl verify` / `vmctl start` log SHA-256 measurements
- **Companion AI Suite & Workstations** — **[Workstations Portal](https://ratan-patel.github.io/workstations.html)** · **[Ratan-patel.github.io](https://github.com/Ratan-patel/Ratan-patel.github.io)**

## Quick Start

```bash
bash .devcontainer/setup.sh
vmctl profile
vmctl status
vmctl harden-check
vmctl llm2026-check .
```

Switch to RatanSec OS:
```bash
vmctl stop
vmctl start ratansec
```

> ⚠️ **Authorized testing only.** Operate security tools exclusively against labs, CTFs, owned systems, or written-authorized targets.

Maintained by **[Ratan Kumar Patel](https://ratan-patel.github.io/)** — Founder @ [**Swastik Equator**](https://swastik-equator.vercel.app/) · [RatanSec Academy](https://ratan-patel.github.io/academy.html) · [Workstations](https://ratan-patel.github.io/workstations.html).
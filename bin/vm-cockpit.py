#!/usr/bin/env python3
"""
Ratan OS Cloud VM Command Center (vm-cockpit v3.0.0)
Zero-dependency loopback Web UI for managing Ratan OS Cloud VM (QEMU + noVNC)
inside GitHub Codespaces or localhost. No password required on 127.0.0.1
(GitHub Codespaces already protects private forwarded ports via OAuth).
Set VM_COCKPIT_TOKEN when binding to a non-loopback address.
"""

from __future__ import annotations

import argparse
import hashlib
import hmac
import html
import json
import os
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse
import urllib.error
import urllib.request

VERSION = "3.0.0"
LOCAL_HOSTS = {"127.0.0.1", "localhost", "::1"}
ISO_NAME = "Ratan-OS-Lite-GUI-7.3-amd64.iso"
ISO_EXPECTED_SHA256 = "687c763c7c139d6a9a8d6c86d24a241763eb9dcb1e75efc91ac16400116551f7"
TOOLKIT_DIR = Path("/opt/ratan-os")
SNAP_NAME_RX = re.compile(r"^[A-Za-z0-9._-]{1,40}$")
ALLOWED_MODES = {"ratan-gui", "alpine", "ratansec"}
MAX_BODY_BYTES = 256 * 1024

SECURITY_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Permissions-Policy": "geolocation=(), microphone=(), camera=()",
    "Content-Security-Policy": (
        "default-src 'self'; script-src 'self' 'unsafe-inline'; "
        "style-src 'self' 'unsafe-inline'; img-src 'self' data:; "
        "connect-src 'self'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'"
    ),
}

DASHBOARD_HTML = r"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Ratan OS AI-Native VM Command Center v3.0</title>
  <style>
    :root { --bg:#04070e; --panel:#0b1322; --panel2:#101b30; --line:#1c2e4e; --txt:#edf3ff; --dim:#93a8cc; --accent:#37f2a1; --cyan:#22d3ee; --amber:#ffba49; --red:#ff6b86; --mono:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace; }
    * { box-sizing:border-box; }
    body { margin:0; font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif; background:radial-gradient(circle at 85% 0%,rgba(55,242,161,.08),transparent 38%),var(--bg); color:var(--txt); line-height:1.5; }
    header { padding:16px 20px; border-bottom:1px solid var(--line); background:rgba(7,13,24,.94); display:flex; gap:12px; flex-wrap:wrap; align-items:center; justify-content:space-between; }
    h1 { margin:0; font-size:1.18rem; color:var(--accent); }
    .sub { color:var(--dim); font-size:.82rem; margin:2px 0 0; }
    main { width:min(1180px,95%); margin:18px auto 48px; }
    .badges { display:flex; gap:8px; flex-wrap:wrap; }
    .pill { font-size:.74rem; padding:4px 10px; border-radius:999px; border:1px solid var(--line); background:var(--panel2); color:var(--txt); font-weight:600; }
    .pill.ok { border-color:var(--accent); color:var(--accent); }
    .pill.warn { border-color:var(--amber); color:var(--amber); }
    .grid { display:grid; grid-template-columns:repeat(auto-fit,minmax(290px,1fr)); gap:14px; margin-top:14px; }
    .card { background:var(--panel); border:1px solid var(--line); border-radius:14px; padding:16px; display:flex; flex-direction:column; gap:10px; }
    .card h2 { margin:0; font-size:.98rem; color:var(--cyan); }
    .kpis { display:grid; grid-template-columns:repeat(2,1fr); gap:8px; }
    .kpi { background:var(--panel2); border:1px solid var(--line); border-radius:10px; padding:9px; }
    .kpi .v { font-size:1.05rem; font-weight:700; color:var(--accent); font-family:var(--mono); }
    .kpi .l { font-size:.72rem; color:var(--dim); }
    .row { display:flex; gap:8px; flex-wrap:wrap; align-items:center; }
    button, a.btn { cursor:pointer; font-weight:650; font-size:.82rem; border-radius:9px; padding:8px 12px; border:1px solid var(--line); background:var(--panel2); color:var(--txt); text-decoration:none; display:inline-flex; align-items:center; gap:6px; }
    button.primary, a.btn.primary { background:var(--accent); color:#04150e; border-color:var(--accent); }
    button.danger { border-color:var(--red); color:var(--red); }
    button:disabled { opacity:.5; cursor:wait; }
    input, select, textarea { width:100%; background:#050a14; border:1px solid var(--line); color:var(--txt); border-radius:9px; padding:8px 10px; font-family:var(--mono); font-size:.8rem; }
    textarea { min-height:92px; resize:vertical; }
    label { font-size:.76rem; color:var(--dim); display:block; margin-bottom:3px; }
    pre.out { margin:0; background:#050a14; border:1px solid var(--line); border-radius:10px; padding:10px; font-family:var(--mono); font-size:.76rem; white-space:pre-wrap; overflow:auto; max-height:260px; color:#d8e6ff; }
    footer { margin-top:26px; text-align:center; color:var(--dim); font-size:.78rem; }
  </style>
</head>
<body>
  <header>
    <div>
      <h1>🖥️ Ratan OS AI-Native VM Command Center v3.0</h1>
      <p class="sub">Turnkey QEMU + noVNC Lab · Direct Login (no password on 127.0.0.1) · Late-2026 Standards · Authorized testing only</p>
    </div>
    <div class="badges">
      <span class="pill ok" id="b-auth">Auth: Direct Loopback</span>
      <span class="pill" id="b-vm">VM: Checking...</span>
      <a class="btn primary" id="novnc-link" href="http://127.0.0.1:6080/vnc.html?autoconnect=1&resize=scale" target="_blank" rel="noopener noreferrer">Open Desktop (noVNC :6080)</a>
    </div>
  </header>
  <main>
    <div class="grid">
      <section class="card">
        <h2>1. VM Telemetry &amp; Assets</h2>
        <div class="kpis">
          <div class="kpi"><div class="v" id="k-state">—</div><div class="l">QEMU State</div></div>
          <div class="kpi"><div class="v" id="k-accel">—</div><div class="l">Hypervisor Accel</div></div>
          <div class="kpi"><div class="v" id="k-disk">—</div><div class="l">Free Host Disk</div></div>
          <div class="kpi"><div class="v" id="k-iso">—</div><div class="l">Lite GUI 7.3 ISO</div></div>
        </div>
        <div class="row">
          <button id="btn-refresh" type="button">↻ Refresh</button>
          <a class="btn" href="https://ratan-patel.github.io/online.html" target="_blank" rel="noopener noreferrer">RatanSec AI Hub</a>
        </div>
        <pre class="out" id="status-out">Loading VM status...</pre>
      </section>

      <section class="card">
        <h2>2. Boot &amp; Lifecycle Control</h2>
        <p class="sub">Switch boot image safely on loopback <code>127.0.0.1</code> (noVNC port <code>6080</code>).</p>
        <div class="row">
          <button class="primary" data-boot="ratan-gui" type="button">Boot Lite GUI 7.3</button>
          <button data-boot="alpine" type="button">Boot Alpine Linux</button>
          <button data-boot="ratansec" type="button">Boot RatanSec qcow2</button>
          <button class="danger" id="btn-stop" type="button">Stop VM</button>
        </div>
        <div class="row">
          <button id="btn-logs" type="button">Tail QEMU Logs</button>
          <button id="btn-profile" type="button">Hardening Profile</button>
        </div>
        <pre class="out" id="ctrl-out">Select an action above.</pre>
      </section>

      <section class="card">
        <h2>3. Hardening Audit (PQC / CIS / SARIF)</h2>
        <p class="sub">Runs <code>vmctl harden-check</code> against this host (FIPS 203 ML-KEM, OpenSSH KEX, perms).</p>
        <div class="row">
          <button class="primary" id="btn-harden" type="button">Run Harden Check</button>
          <button id="btn-sarif" type="button">Download SARIF 2.1.0</button>
        </div>
        <pre class="out" id="harden-out">Click "Run Harden Check" to audit host posture.</pre>
      </section>

      <section class="card">
        <h2>4. Snapshots Manager (Stopped VM)</h2>
        <label for="snap-name">Snapshot name (letters, digits, ., _, -)</label>
        <input id="snap-name" type="text" placeholder="clean-baseline-1" maxlength="40" />
        <div class="row">
          <button id="btn-snap-list" type="button">List</button>
          <button class="primary" id="btn-snap-create" type="button">Create</button>
          <button class="danger" id="btn-snap-del" type="button">Delete</button>
        </div>
        <pre class="out" id="snap-out">Stop VM before creating/deleting qcow2 snapshots.</pre>
      </section>

      <section class="card">
        <h2>5. CVSS v4.0 + EPSS v4 + KEV Triage</h2>
        <div class="row" style="flex-wrap:nowrap">
          <div style="flex:1"><label for="tr-cvss">CVSS (0-10)</label><input id="tr-cvss" type="number" step="0.1" min="0" max="10" value="9.8" /></div>
          <div style="flex:1"><label for="tr-epss">EPSS (%)</label><input id="tr-epss" type="number" step="0.1" min="0" max="100" value="42.5" /></div>
        </div>
        <label><input id="tr-kev" type="checkbox" style="width:auto;margin-right:6px" checked />Listed in CISA KEV</label>
        <div class="row"><button class="primary" id="btn-triage" type="button">Calculate SLA Priority</button></div>
        <pre class="out" id="tr-out">Run triage to compute SLA &amp; EU CRA Art. 14 priority.</pre>
      </section>

      <section class="card">
        <h2>6. CycloneDX 1.6/1.7 &amp; OpenVEX Verifier</h2>
        <label for="sbom-in">Paste SBOM / CBOM / OpenVEX JSON</label>
        <textarea id="sbom-in" placeholder='{"bomFormat":"CycloneDX","specVersion":"1.7","version":1,"components":[]}'></textarea>
        <div class="row"><button class="primary" id="btn-sbom" type="button">Verify Manifest</button></div>
        <pre class="out" id="sbom-out">Paste JSON and click Verify Manifest.</pre>
      </section>

      <section class="card">
        <h2>7. VM Escape &amp; Auto-Sizing Guard</h2>
        <p class="sub">Checks QEMU sandbox, isolation &amp; host headroom (2026 QEMU/vhost CVE defense).</p>
        <div class="row">
          <button class="primary" id="btn-escape" type="button">Run Escape Check</button>
          <button id="btn-profile-v2" type="button">Auto-Size Profile</button>
        </div>
        <pre class="out" id="esc-out">Run check to inspect QEMU runtime isolation.</pre>
      </section>

      <section class="card">
        <h2>8. 2026 AI &amp; Supply-Chain Arsenal + ML-BOM</h2>
        <p class="sub">Audits Garak, Promptfoo, PyRIT, OpenGrep, Syft, Grype, OSV, Cosign, SLSA v1.2, bwrap, eBPF.</p>
        <div class="row">
          <button class="primary" id="btn-aitools" type="button">Scan Arsenal</button>
          <button id="btn-mlbom" type="button">Download ML-BOM 1.7</button>
        </div>
        <pre class="out" id="aitools-out">Click "Scan Arsenal" to inspect installed 2026 tooling.</pre>
      </section>

      <section class="card">
        <h2>9. OWASP ASI01–10 &amp; MCP 2026-07-28 Auditor</h2>
        <label for="mcp-in">Paste agent / MCP config JSON, YAML, or policy</label>
        <textarea id="mcp-in" placeholder='{"transport":"https://mcp.example.com","mode":"stateless","auth":"OAuth 2.1 PKCE RFC 9728","origin_allowlist":["https://app.example.com"]}'></textarea>
        <div class="row"><button class="primary" id="btn-mcp-audit" type="button">Audit MCP + Agentic</button></div>
        <pre class="out" id="mcp-out">Paste config and click Audit MCP + Agentic.</pre>
      </section>

      <section class="card">
        <h2>10. Built-In Free AI Copilot (ASI03 Guard)</h2>
        <label for="ai-q">Ask in Hinglish or English (zero API key — secrets redacted outbound)</label>
        <textarea id="ai-q" placeholder="e.g. A2A v1.0, CISA 2026 SBOM aur OWASP LLM 2026 ke best hardening tips batao"></textarea>
        <div class="row"><button class="primary" id="btn-ai-ask" type="button">Ask Free AI</button></div>
        <pre class="out" id="ai-out">Built-in Gemini backend active (keyless + ASI03 outbound secret redaction).</pre>
      </section>

      <section class="card">
        <h2>11. A2A v1.0.0 Agent Card Auditor</h2>
        <label for="a2a-in">Paste Linux Foundation A2A v1.0.0 Agent Card JSON</label>
        <textarea id="a2a-in" placeholder='{"name":"lab-agent","version":"1.0.0","supportedInterfaces":[{"url":"https://agent.example.com/a2a"}]}'></textarea>
        <div class="row"><button class="primary" id="btn-a2a-audit" type="button">Audit A2A Card</button></div>
        <pre class="out" id="a2a-out" aria-live="polite">Validates required fields, HTTPS/SSRF, auth schemes, and skill tool-poisoning.</pre>
      </section>

      <section class="card">
        <h2>12. CISA July 2026 SBOM (17-Field) Validator</h2>
        <label for="cisa-in">Paste CycloneDX 1.7 or SPDX 3.0.1 JSON</label>
        <textarea id="cisa-in" placeholder='{"bomFormat":"CycloneDX","specVersion":"1.7","version":1,"components":[]}'></textarea>
        <div class="row"><button class="primary" id="btn-cisa-audit" type="button">Validate CISA 2026</button></div>
        <pre class="out" id="cisa-out" aria-live="polite">Checks 17 minimum elements, transitive deps, SWID deprecation, OpenVEX, &amp; DTrack v4 EOL.</pre>
      </section>

      <section class="card">
        <h2>13. OWASP LLM Top 10 2026 + MCP + PQC</h2>
        <label for="llm26-in">Paste snippet (or click Scan Repo to check workspace)</label>
        <textarea id="llm26-in" placeholder="e.g. subprocess.run(cmd, shell=True) or el.innerHTML = out"></textarea>
        <div class="row">
          <button class="primary" id="btn-llm26-repo" type="button">Scan Repo</button>
          <button id="btn-llm26-paste" type="button">Scan Snippet</button>
        </div>
        <pre class="out" id="llm26-out" aria-live="polite">Checks LLM01:2026–LLM10:2026, OWASP MCP Top 10, &amp; NIST PQC (FIPS 203/204/205, 206, HQC).</pre>
      </section>
    </div>
    <footer>Ratan OS AI-Native VM Command Center v3.0.0 · Zero pip dependencies · Loopback hardened</footer>
  </main>
  <script>
  (() => {
    "use strict";
    const $ = (id) => document.getElementById(id);
    const hashTok = new URLSearchParams((location.hash || "").replace(/^#/, "")).get("token");
    if (hashTok) {
      try { sessionStorage.setItem("vm_cockpit_tok", hashTok); } catch (_) {}
      history.replaceState(null, "", location.pathname + location.search);
    }
    const tok = hashTok || (() => { try { return sessionStorage.getItem("vm_cockpit_tok") || ""; } catch (_) { return ""; } })();

    async function api(path, body = null) {
      const headers = { "Accept": "application/json" };
      if (tok) headers["X-Cockpit-Token"] = tok;
      const opts = { method: body ? "POST" : "GET", headers };
      if (body) {
        headers["Content-Type"] = "application/json";
        opts.body = JSON.stringify(body);
      }
      const res = await fetch(path, opts);
      const data = await res.json().catch(() => ({ error: "Invalid JSON response" }));
      if (!res.ok) throw new Error(data.error || `HTTP ${res.status}`);
      return data;
    }

    function updateNoVncHref(port) {
      const host = location.hostname;
      if (host.endsWith(".app.github.dev")) {
        const mapped = host.replace(/-\d+\.app\.github\.dev$/, `-${port}.app.github.dev`);
        $("novnc-link").href = `https://${mapped}/vnc.html?autoconnect=1&resize=scale`;
      } else {
        $("novnc-link").href = `http://127.0.0.1:${port}/vnc.html?autoconnect=1&resize=scale`;
      }
    }

    async function loadStatus() {
      try {
        const d = await api("/api/status");
        $("b-auth").textContent = d.auth_required ? "Auth: Token Required" : "Auth: Direct Login";
        $("b-vm").textContent = d.vm_running ? `VM: RUNNING (PID ${d.vm_pid})` : "VM: STOPPED";
        $("b-vm").className = "pill " + (d.vm_running ? "ok" : "warn");
        $("k-state").textContent = d.vm_running ? "RUNNING" : "STOPPED";
        $("k-accel").textContent = (d.info && d.info.accel ? d.info.accel : "tcg").toUpperCase();
        $("k-disk").textContent = d.disk_free || "—";
        $("k-iso").textContent = d.iso_status || "MISSING";
        updateNoVncHref(d.novnc_port || 6080);
        $("status-out").textContent = d.raw_status || JSON.stringify(d, null, 2);
      } catch (e) {
        $("status-out").textContent = "Error: " + e.message;
      }
    }

    $("btn-refresh").addEventListener("click", loadStatus);
    document.querySelectorAll("[data-boot]").forEach((b) => {
      b.addEventListener("click", async () => {
        b.disabled = true;
        $("ctrl-out").textContent = `Starting ${b.dataset.boot}...`;
        try {
          const r = await api("/api/vm/start", { mode: b.dataset.boot });
          $("ctrl-out").textContent = r.output || "Started.";
          loadStatus();
        } catch (e) {
          $("ctrl-out").textContent = "Error: " + e.message;
        } finally {
          b.disabled = false;
        }
      });
    });
    $("btn-escape").addEventListener("click", async () => {
      $("esc-out").textContent = "Checking VM escape heuristics...";
      try { const r = await api("/api/escape-check"); $("esc-out").textContent = r.output || "OK"; }
      catch (e) { $("esc-out").textContent = "Error: " + e.message; }
    });
    $("btn-profile-v2").addEventListener("click", async () => {
      try { const r = await api("/api/profile"); $("esc-out").textContent = r.output || ""; }
      catch (e) { $("esc-out").textContent = "Error: " + e.message; }
    });
    $("btn-aitools").addEventListener("click", async () => {
      $("aitools-out").textContent = "Scanning 2026 AI & security arsenal...";
      try {
        const r = await api("/api/ai-tools");
        const d = r.result || {};
        const lines = [`Installed: ${d.installed || 0}/${d.total || 0}`];
        (d.tools || []).forEach((t) => lines.push(`[${t.installed ? "OK  " : "MISS"}] ${t.name} (${t.category}) — ${t.installed ? t.path : t.install}`));
        $("aitools-out").textContent = lines.join("\n");
      } catch (e) { $("aitools-out").textContent = "Error: " + e.message; }
    });
    $("btn-mlbom").addEventListener("click", async () => {
      try {
        const r = await api("/api/mlbom");
        const blob = new Blob([JSON.stringify(r.result, null, 2)], { type: "application/vnd.cyclonedx+json" });
        const a = document.createElement("a");
        a.href = URL.createObjectURL(blob);
        a.download = "ratan-os-vm-mlbom-1.7.cdx.json";
        a.click();
        URL.revokeObjectURL(a.href);
        $("aitools-out").textContent = "Downloaded CycloneDX 1.7 AI/ML-BOM + CBOM (" + ((r.result.components || []).length) + " components).";
      } catch (e) { $("aitools-out").textContent = "Error: " + e.message; }
    });
    $("btn-mcp-audit").addEventListener("click", async () => {
      $("mcp-out").textContent = "Auditing MCP 2026-07-28 & OWASP ASI01-ASI10...";
      try {
        const r = await api("/api/agentic-audit", { payload: $("mcp-in").value });
        $("mcp-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("mcp-out").textContent = "Error: " + e.message; }
    });
    $("btn-ai-ask").addEventListener("click", async () => {
      const q = $("ai-q").value.trim();
      if (!q) return;
      $("btn-ai-ask").disabled = true;
      $("ai-out").textContent = "Redacting secrets (ASI03) & querying Built-In Free AI...";
      try {
        const r = await api("/api/ai-ask", { prompt: q });
        const tag = r.redacted ? ` · ASI03 redacted ${r.redacted} secret(s)` : "";
        $("ai-out").textContent = `[${r.provider || "Built-In AI"}${tag}]\n\n${r.reply || ""}`;
      } catch (e) { $("ai-out").textContent = "Error: " + e.message; }
      finally { $("btn-ai-ask").disabled = false; }
    });
    $("btn-a2a-audit").addEventListener("click", async () => {
      $("a2a-out").textContent = "Auditing A2A v1.0.0 Agent Card...";
      try {
        const r = await api("/api/a2a-audit", { payload: $("a2a-in").value });
        $("a2a-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("a2a-out").textContent = "Error: " + e.message; }
    });
    $("btn-cisa-audit").addEventListener("click", async () => {
      $("cisa-out").textContent = "Validating CISA July 29, 2026 SBOM minimum elements...";
      try {
        const r = await api("/api/sbom-cisa", { payload: $("cisa-in").value });
        $("cisa-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("cisa-out").textContent = "Error: " + e.message; }
    });
    $("btn-llm26-repo").addEventListener("click", async () => {
      $("llm26-out").textContent = "Scanning workspace against OWASP LLM Top 10 2026 + MCP + PQC...";
      try {
        const r = await api("/api/llm2026-check");
        $("llm26-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("llm26-out").textContent = "Error: " + e.message; }
    });
    $("btn-llm26-paste").addEventListener("click", async () => {
      $("llm26-out").textContent = "Scanning snippet against OWASP LLM Top 10 2026...";
      try {
        const r = await api("/api/llm2026-check", { payload: $("llm26-in").value });
        $("llm26-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("llm26-out").textContent = "Error: " + e.message; }
    });
    $("btn-stop").addEventListener("click", async () => {
      $("ctrl-out").textContent = "Stopping VM...";
      try { const r = await api("/api/vm/stop", {}); $("ctrl-out").textContent = r.output || "Stopped."; loadStatus(); }
      catch (e) { $("ctrl-out").textContent = "Error: " + e.message; }
    });
    $("btn-logs").addEventListener("click", async () => {
      try { const r = await api("/api/logs"); $("ctrl-out").textContent = r.output || "(no logs yet)"; }
      catch (e) { $("ctrl-out").textContent = "Error: " + e.message; }
    });
    $("btn-profile").addEventListener("click", async () => {
      try { const r = await api("/api/hardening-profile"); $("ctrl-out").textContent = r.output || ""; }
      catch (e) { $("ctrl-out").textContent = "Error: " + e.message; }
    });
    $("btn-harden").addEventListener("click", async () => {
      $("harden-out").textContent = "Auditing...";
      try { const r = await api("/api/harden-check"); $("harden-out").textContent = JSON.stringify(r.result, null, 2); }
      catch (e) { $("harden-out").textContent = "Error: " + e.message; }
    });
    $("btn-sarif").addEventListener("click", async () => {
      try {
        const r = await api("/api/harden-check?fmt=sarif");
        const blob = new Blob([JSON.stringify(r.result, null, 2)], { type: "application/sarif+json" });
        const a = document.createElement("a");
        a.href = URL.createObjectURL(blob);
        a.download = "vm-harden-check.sarif.json";
        a.click();
        URL.revokeObjectURL(a.href);
      } catch (e) { $("harden-out").textContent = "Error: " + e.message; }
    });
    $("btn-snap-list").addEventListener("click", async () => {
      try { const r = await api("/api/snapshot", { action: "list" }); $("snap-out").textContent = r.output || "(no snapshots)"; }
      catch (e) { $("snap-out").textContent = "Error: " + e.message; }
    });
    $("btn-snap-create").addEventListener("click", async () => {
      try { const r = await api("/api/snapshot", { action: "create", name: $("snap-name").value.trim() }); $("snap-out").textContent = r.output || "Created."; }
      catch (e) { $("snap-out").textContent = "Error: " + e.message; }
    });
    $("btn-snap-del").addEventListener("click", async () => {
      try { const r = await api("/api/snapshot", { action: "delete", name: $("snap-name").value.trim() }); $("snap-out").textContent = r.output || "Deleted."; }
      catch (e) { $("snap-out").textContent = "Error: " + e.message; }
    });
    $("btn-triage").addEventListener("click", async () => {
      try {
        const r = await api("/api/triage", {
          cvss: Number($("tr-cvss").value),
          epss: Number($("tr-epss").value),
          kev: $("tr-kev").checked
        });
        $("tr-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("tr-out").textContent = "Error: " + e.message; }
    });
    $("btn-sbom").addEventListener("click", async () => {
      try {
        const r = await api("/api/verify-sbom", { payload: $("sbom-in").value });
        $("sbom-out").textContent = JSON.stringify(r.result, null, 2);
      } catch (e) { $("sbom-out").textContent = "Error: " + e.message; }
    });
    loadStatus();
  })();
  </script>
</body>
</html>
"""


def find_vmctl() -> str:
    installed = shutil.which("vmctl")
    if installed:
        return installed
    sibling = Path(__file__).resolve().parent / "vmctl"
    if sibling.is_file():
        return str(sibling)
    raise FileNotFoundError("vmctl executable not found")


def run_vmctl(args: list[str], timeout: int = 30) -> subprocess.CompletedProcess[str]:
    vm_dir = os.environ.get("RATAN_VM_DIR", str(Path.home() / ".local/share/ratan-vm"))
    env = os.environ.copy()
    env["RATAN_VM_DIR"] = vm_dir
    return subprocess.run(
        [find_vmctl(), *args],
        capture_output=True,
        text=True,
        timeout=timeout,
        env=env,
        shell=False,
    )


def vm_iso_status(vm_dir: Path) -> str:
    iso = vm_dir / ISO_NAME
    if not iso.is_file():
        return "MISSING"
    if os.environ.get("VM_COCKPIT_SKIP_ISO_HASH") == "1":
        return "PRESENT"
    try:
        # Fast metadata-cached check: only hash once per (size, mtime_ns)
        st = iso.stat()
        key = (st.st_size, st.st_mtime_ns)
        if _ISO_CACHE.get("key") != key:
            h = hashlib.sha256()
            with iso.open("rb") as fh:
                for chunk in iter(lambda: fh.read(1024 * 1024), b""):
                    h.update(chunk)
            _ISO_CACHE["key"] = key
            _ISO_CACHE["sha"] = h.hexdigest()
        return "VERIFIED" if _ISO_CACHE.get("sha") == ISO_EXPECTED_SHA256 else "MISMATCH"
    except OSError:
        return "ERROR"


_ISO_CACHE: dict[str, object] = {}



AI_ENDPOINTS = (
    "https://free-super-agent-ratan.vercel.app/api/chat",
    "https://ratan-patel.vercel.app/api/chat",
)

SECRET_RULES = (
    ("PRIVATE_KEY", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----")),
    ("GH_TOKEN", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b")),
    ("API_KEY", re.compile(r"\bsk-(?:ant-|or-v1-|proj-)?[A-Za-z0-9_-]{16,}\b")),
    ("GROQ_KEY", re.compile(r"\bgsk_[A-Za-z0-9]{20,}\b")),
    ("HF_TOKEN", re.compile(r"\bhf_[A-Za-z0-9]{20,}\b")),
    ("GOOGLE_KEY", re.compile(r"\bAIza[0-9A-Za-z_-]{20,}\b")),
    ("AWS_KEY", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("JWT", re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*")),
    ("BEARER_TOKEN", re.compile(r"(Bearer\s+)[A-Za-z0-9._-]{20,}", re.I)),
    ("DB_URL", re.compile(r"\b(?:postgres|postgresql|mysql|mongodb|redis)(?:\+\w+)?://[^\s\"'`]+", re.I)),
)


def redact_secrets(text: str) -> tuple[str, int]:
    out = str(text or "")
    count = 0
    for label, rx in SECRET_RULES:
        def _repl(m):
            nonlocal count
            count += 1
            if label == "BEARER_TOKEN":
                return m.group(1) + "[REDACTED_TOKEN]"
            return f"[REDACTED_{label}]"
        out = rx.sub(_repl, out)
    return out, count


def ask_builtin_ai(prompt: str) -> dict:
    clean, redacted = redact_secrets(prompt[:6000])
    payload = json.dumps({
        "messages": [{"role": "user", "content": clean}],
        "mode": "security",
        "system": (
            "You are Ratan OS VM AI Copilot v3.0 (authorized cybersecurity, Linux/QEMU hardening, "
            "A2A v1.0.0, CISA July 2026 SBOM, OWASP LLM Top 10 2026 v1.0, OWASP MCP Top 10, "
            "OWASP Agentic ASI01-ASI10, MCP 2026-07-28, CycloneDX 1.7 CBOM/ML-BOM, "
            "NIST PQC FIPS 203/204/205 + draft 206 FN-DSA + HQC). "
            "Reply concisely in Hinglish or English matching the user. Never provide destructive/unauthorized payloads."
        ),
    }).encode("utf-8")
    last_err = "All built-in AI backends unreachable."
    for url in AI_ENDPOINTS:
        try:
            req = urllib.request.Request(
                url,
                data=payload,
                headers={"Content-Type": "application/json", "Accept": "application/json"},
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=18) as resp:
                data = json.loads(resp.read().decode("utf-8", "replace"))
                reply = data.get("reply") or data.get("text") or data.get("message") or ""
                if not reply and isinstance(data.get("choices"), list) and data["choices"]:
                    reply = data["choices"][0].get("message", {}).get("content", "")
                if reply:
                    return {"ok": True, "reply": str(reply), "provider": url.split("/")[2], "redacted": redacted}
        except Exception as exc:
            last_err = str(exc)
    return {"ok": False, "error": last_err, "redacted": redacted}


def make_handler(auth_token: str, novnc_port: int):
    class CockpitHandler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt: str, *args) -> None:  # pragma: no cover
            pass

        def _sec_headers(self) -> None:
            for k, v in SECURITY_HEADERS.items():
                self.send_header(k, v)

        def _send_json(self, payload: dict, status: int = 200) -> None:
            raw = json.dumps(payload).encode("utf-8")
            self.send_response(status)
            self._sec_headers()
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _is_authorized(self, path: str) -> bool:
            if not auth_token or path in ("/", "/index.html", "/healthz"):
                return True
            cand = (self.headers.get("X-Cockpit-Token") or "").strip()
            auth = self.headers.get("Authorization", "")
            if not cand and auth.lower().startswith("bearer "):
                cand = auth[7:].strip()
            if not cand:
                return False
            return hmac.compare_digest(cand.encode("utf-8"), auth_token.encode("utf-8"))

        def _origin_ok(self) -> bool:
            origin = (self.headers.get("Origin") or "").strip()
            if not origin:
                return True
            host = (self.headers.get("Host") or "").strip().lower()
            parsed_o = urlparse(origin)
            o_host = (parsed_o.netloc or "").lower()
            if o_host == host:
                return True
            return parsed_o.hostname in LOCAL_HOSTS and host.split(":", 1)[0] in LOCAL_HOSTS

        def _read_json(self) -> dict:
            length = int(self.headers.get("Content-Length", "0") or 0)
            if length < 0 or length > MAX_BODY_BYTES:
                raise ValueError("Payload too large (max 256 KB)")
            if length == 0:
                return {}
            data = json.loads(self.rfile.read(length).decode("utf-8", "replace"))
            if not isinstance(data, dict):
                raise ValueError("Expected JSON object")
            return data

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            path = parsed.path
            if path == "/healthz":
                return self._send_json({"ok": True, "service": "ratan-vm-cockpit", "version": VERSION, "auth_required": bool(auth_token)})
            if not self._is_authorized(path):
                return self._send_json({"error": "Token required (X-Cockpit-Token)"}, 401)
            if path in ("/", "/index.html"):
                body = DASHBOARD_HTML.encode("utf-8")
                self.send_response(200)
                self._sec_headers()
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            if path == "/api/status":
                vm_dir = Path(os.environ.get("RATAN_VM_DIR", str(Path.home() / ".local/share/ratan-vm")))
                info = {}
                try:
                    inf_p = run_vmctl(["info", "--json"], timeout=8)
                    if inf_p.returncode == 0:
                        info = json.loads(inf_p.stdout)
                except Exception:
                    info = {}
                raw_status = ""
                try:
                    st_p = run_vmctl(["status"], timeout=8)
                    raw_status = (st_p.stdout + st_p.stderr).strip()
                except Exception as exc:
                    raw_status = f"status unavailable: {exc}"
                pid_file = vm_dir / "qemu.pid"
                vm_pid = ""
                vm_running = False
                if pid_file.is_file():
                    cand = pid_file.read_text(encoding="utf-8", errors="ignore").strip()
                    if cand.isdigit():
                        proc_cmd = Path(f"/proc/{cand}/cmdline")
                        if proc_cmd.is_file() and b"qemu" in proc_cmd.read_bytes():
                            vm_pid = cand
                            vm_running = True
                try:
                    du = shutil.disk_usage(str(vm_dir if vm_dir.exists() else Path.home()))
                    disk_free = f"{du.free / (1024**3):.1f} GB"
                except OSError:
                    disk_free = "—"
                return self._send_json({
                    "ok": True,
                    "version": VERSION,
                    "auth_required": bool(auth_token),
                    "novnc_port": novnc_port,
                    "vm_running": vm_running,
                    "vm_pid": vm_pid,
                    "disk_free": disk_free,
                    "iso_status": vm_iso_status(vm_dir),
                    "toolkit_present": TOOLKIT_DIR.is_dir(),
                    "info": info,
                    "raw_status": raw_status,
                })
            if path == "/api/harden-check":
                fmt = "sarif" if "fmt=sarif" in parsed.query else "json"
                flag = "--sarif" if fmt == "sarif" else "--json"
                p = run_vmctl(["harden-check", flag], timeout=20)
                try:
                    result = json.loads(p.stdout)
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "harden-check failed"}, 500)
                return self._send_json({"ok": True, "format": fmt, "result": result})
            if path == "/api/hardening-profile":
                p = run_vmctl(["hardening-profile"], timeout=10)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()})
            if path == "/api/logs":
                p = run_vmctl(["logs"], timeout=10)
                out = (p.stdout + p.stderr).strip()
                return self._send_json({"ok": True, "output": out[-8000:] if out else "(no logs yet)"})
            if path == "/api/profile":
                p = run_vmctl(["profile"], timeout=10)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()})
            if path == "/api/escape-check":
                p = run_vmctl(["escape-check"], timeout=15)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()})
            if path == "/api/ai-tools":
                p = run_vmctl(["ai-tools", "--json"], timeout=12)
                try:
                    return self._send_json({"ok": True, "result": json.loads(p.stdout)})
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "ai-tools failed"}, 500)
            if path == "/api/mlbom":
                p = run_vmctl(["mlbom"], timeout=12)
                try:
                    return self._send_json({"ok": True, "result": json.loads(p.stdout)})
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "mlbom failed"}, 500)
            if path == "/api/llm2026-check":
                repo_root = str(Path(__file__).resolve().parent.parent)
                p = run_vmctl(["llm2026-check", repo_root, "--json"], timeout=25)
                try:
                    return self._send_json({"ok": True, "result": json.loads(p.stdout)})
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "llm2026-check failed"}, 500)
            return self._send_json({"error": "Not found"}, 404)

        def do_POST(self) -> None:
            parsed = urlparse(self.path)
            path = parsed.path
            if not self._is_authorized(path):
                return self._send_json({"error": "Token required (X-Cockpit-Token)"}, 401)
            if not self._origin_ok():
                return self._send_json({"error": "Cross-origin POST blocked"}, 403)
            try:
                body = self._read_json()
            except Exception as exc:
                return self._send_json({"error": str(exc)}, 400)

            if path == "/api/vm/start":
                mode = str(body.get("mode", "ratan-gui")).strip()
                if mode not in ALLOWED_MODES:
                    return self._send_json({"error": "Invalid boot mode"}, 400)
                if mode == "ratan-gui":
                    iso = Path(os.environ.get("RATAN_VM_DIR", str(Path.home() / ".local/share/ratan-vm"))) / ISO_NAME
                    if not iso.is_file():
                        return self._send_json({"error": f"ISO not found: {html.escape(str(iso))}"}, 400)
                    p = run_vmctl(["start", "iso", str(iso)], timeout=45)
                else:
                    p = run_vmctl(["start", mode], timeout=45)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()}, 200 if p.returncode == 0 else 500)

            if path == "/api/vm/stop":
                p = run_vmctl(["stop"], timeout=25)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()})

            if path == "/api/snapshot":
                action = str(body.get("action", "list")).strip()
                if action == "list":
                    p = run_vmctl(["snapshot", "list"], timeout=15)
                    return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()})
                if action not in ("create", "delete", "restore"):
                    return self._send_json({"error": "Invalid snapshot action"}, 400)
                name = str(body.get("name", "")).strip()
                if not SNAP_NAME_RX.match(name):
                    return self._send_json({"error": "Invalid snapshot name (1-40 chars: A-Z a-z 0-9 . _ -)"}, 400)
                p = run_vmctl(["snapshot", action, name], timeout=30)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()}, 200 if p.returncode == 0 else 400)

            if path == "/api/triage":
                try:
                    cvss = float(body.get("cvss", 0))
                    epss = float(body.get("epss", 0))
                    if not (0.0 <= cvss <= 10.0 and 0.0 <= epss <= 100.0):
                        raise ValueError("Out of range")
                except (TypeError, ValueError):
                    return self._send_json({"error": "CVSS must be 0..10 and EPSS must be 0..100"}, 400)
                kev = "true" if body.get("kev") else "false"
                p = run_vmctl(["triage", f"{cvss:.1f}", f"{epss:.1f}", kev], timeout=10)
                try:
                    res = json.loads(p.stdout)
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "triage failed"}, 400)
                return self._send_json({"ok": p.returncode == 0, "result": res})

            if path == "/api/verify-sbom":
                payload = str(body.get("payload", "")).strip()
                if not payload:
                    return self._send_json({"error": "Empty JSON payload"}, 400)
                try:
                    json.loads(payload)
                except json.JSONDecodeError as exc:
                    return self._send_json({"error": f"Invalid JSON: {exc.msg}"}, 400)
                tf_path = ""
                try:
                    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tf:
                        tf.write(payload)
                        tf_path = tf.name
                    p = run_vmctl(["verify-sbom", tf_path], timeout=15)
                finally:
                    if tf_path:
                        Path(tf_path).unlink(missing_ok=True)
                try:
                    res = json.loads(p.stdout)
                except json.JSONDecodeError:
                    res = {"raw": (p.stdout + p.stderr).strip(), "exit_code": p.returncode}
                return self._send_json({"ok": p.returncode == 0, "result": res}, 200 if p.returncode == 0 else 400)

            if path == "/api/agentic-audit":
                payload = str(body.get("payload", "")).strip()
                if not payload:
                    return self._send_json({"error": "Empty config payload"}, 400)
                tf_path = ""
                try:
                    with tempfile.NamedTemporaryFile("w", suffix=".conf", delete=False, encoding="utf-8") as tf:
                        tf.write(payload)
                        tf_path = tf.name
                    p = run_vmctl(["mcp-audit", tf_path], timeout=12)
                finally:
                    if tf_path:
                        Path(tf_path).unlink(missing_ok=True)
                try:
                    res = json.loads(p.stdout)
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "mcp-audit failed"}, 500)
                return self._send_json({"ok": p.returncode == 0, "result": res})

            if path in ("/api/a2a-audit", "/api/sbom-cisa"):
                payload = str(body.get("payload", "")).strip()
                if not payload:
                    return self._send_json({"error": "Empty JSON payload"}, 400)
                try:
                    json.loads(payload)
                except json.JSONDecodeError as exc:
                    return self._send_json({"error": f"Invalid JSON: {exc.msg}"}, 400)
                cmd = "a2a-audit" if path == "/api/a2a-audit" else "sbom-cisa"
                tf_path = ""
                try:
                    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tf:
                        tf.write(payload)
                        tf_path = tf.name
                    p = run_vmctl([cmd, tf_path, "--json"], timeout=15)
                finally:
                    if tf_path:
                        Path(tf_path).unlink(missing_ok=True)
                try:
                    res = json.loads(p.stdout)
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or f"{cmd} failed"}, 500)
                return self._send_json({"ok": p.returncode == 0, "result": res}, 200 if p.returncode == 0 else 400)

            if path == "/api/llm2026-check":
                payload = str(body.get("payload", "")).strip()
                if not payload:
                    return self._send_json({"error": "Empty code/config snippet"}, 400)
                tf_path = ""
                try:
                    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as tf:
                        tf.write(payload)
                        tf_path = tf.name
                    p = run_vmctl(["llm2026-check", tf_path, "--json"], timeout=15)
                finally:
                    if tf_path:
                        Path(tf_path).unlink(missing_ok=True)
                try:
                    res = json.loads(p.stdout)
                except json.JSONDecodeError:
                    return self._send_json({"error": (p.stdout + p.stderr).strip() or "llm2026-check failed"}, 500)
                return self._send_json({"ok": p.returncode == 0, "result": res})

            if path == "/api/ai-ask":
                prompt = str(body.get("prompt", "")).strip()
                if not prompt:
                    return self._send_json({"error": "Empty prompt"}, 400)
                res = ask_builtin_ai(prompt)
                return self._send_json(res, 200 if res.get("ok") else 502)

            return self._send_json({"error": "Not found"}, 404)

    return CockpitHandler


def create_server(host: str = "127.0.0.1", port: int = 8090, token: str | None = None, novnc_port: int = 6080) -> ThreadingHTTPServer:
    if token is None:
        token = os.environ.get("VM_COCKPIT_TOKEN", "").strip()
        if not token and host not in LOCAL_HOSTS:
            token = secrets.token_urlsafe(16)
    return ThreadingHTTPServer((host, port), make_handler(token, novnc_port))


def main() -> int:
    ap = argparse.ArgumentParser(description=f"Ratan OS Cloud VM Command Center v{VERSION}")
    ap.add_argument("--host", default=os.environ.get("RATAN_VM_BIND_HOST", "127.0.0.1"))
    ap.add_argument("--port", type=int, default=int(os.environ.get("RATAN_VM_HUB_PORT", "8090")))
    ap.add_argument("--novnc-port", type=int, default=int(os.environ.get("RATAN_NOVNC_PORT", "6080")))
    args = ap.parse_args()
    srv = create_server(host=args.host, port=args.port, novnc_port=args.novnc_port)
    actual_port = srv.server_address[1]
    url = f"http://{'127.0.0.1' if args.host == '0.0.0.0' else args.host}:{actual_port}"
    print(f"Ratan OS Cloud VM Command Center v{VERSION} live: {url}", flush=True)
    if args.host not in LOCAL_HOSTS:
        print("Token auth enabled for non-loopback binding.", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())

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
  <title>RatanSec Unified Cloud Workstation v3.0</title>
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
      <h1>🖥️ RatanSec Unified Cloud Workstation v3.0</h1>
      <p class="sub">Turnkey QEMU + noVNC Lab · Direct Login (no password on 127.0.0.1) · Authorized testing only</p>
    </div>
    <div class="badges">
      <span class="pill ok" id="b-auth">Auth: Direct Loopback</span>
      <span class="pill" id="b-vm">VM: Checking...</span>
      <a class="btn primary" id="vajra-link" href="http://127.0.0.1:8080/" target="_blank" rel="noopener noreferrer">Operation Vajra (:8080)</a>
      <a class="btn" id="ratansec-link" href="http://127.0.0.1:8000/" target="_blank" rel="noopener noreferrer">RatanSec OS (:8000)</a>
      <a class="btn" id="novnc-link" href="http://127.0.0.1:6080/vnc.html?autoconnect=1&resize=scale" target="_blank" rel="noopener noreferrer">Desktop (:6080)</a>
    </div>
  </header>
  <main>
    <div class="grid">
      <section class="card" style="grid-column:1 / -1">
        <h2>⚡ Unified Workstation Services (Zero Password on Loopback)</h2>
        <div class="row" id="suite-row">
          <span class="pill" id="s-vajra">Operation Vajra :8080 — checking…</span>
          <span class="pill" id="s-ratansec">RatanSec OS :8000 — checking…</span>
          <span class="pill" id="s-desktop">Ratan OS VM :6080 — checking…</span>
          <button id="btn-restart-suite" type="button">↻ Start / Restart Vajra + RatanSec OS</button>
        </div>
        <pre class="out" id="suite-out" style="display:none"></pre>
      </section>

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
    </div>
    <footer>RatanSec Unified Cloud Workstation v3.0.0 · Zero pip dependencies · Loopback hardened</footer>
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

    function portUrl(port, path = "/") {
      const host = location.hostname;
      if (host.endsWith(".app.github.dev")) {
        const mapped = host.replace(/-\d+\.app\.github\.dev$/, `-${port}.app.github.dev`);
        return `https://${mapped}${path}`;
      }
      return `http://127.0.0.1:${port}${path}`;
    }
    function updateLinks(svcs, novncPort) {
      $("novnc-link").href = portUrl(novncPort || 6080, "/vnc.html?autoconnect=1&resize=scale");
      const vp = (svcs && svcs.vajra && svcs.vajra.port) || 8080;
      const rp = (svcs && svcs.ratansec && svcs.ratansec.port) || 8000;
      $("vajra-link").href = portUrl(vp, "/");
      $("ratansec-link").href = portUrl(rp, "/");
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
        updateLinks(d.services, d.novnc_port || 6080);
        if (d.services) {
          const v = d.services.vajra || {};
          const r = d.services.ratansec || {};
          $("s-vajra").textContent = v.up ? `Operation Vajra :${v.port} — LIVE (${v.version || "v2.11"})` : `Operation Vajra :${v.port} — offline`;
          $("s-vajra").className = "pill " + (v.up ? "ok" : "warn");
          $("s-ratansec").textContent = r.up ? `RatanSec OS :${r.port} — LIVE` : `RatanSec OS :${r.port} — offline`;
          $("s-ratansec").className = "pill " + (r.up ? "ok" : "warn");
          $("s-desktop").textContent = d.vm_running ? `Ratan OS VM :${d.novnc_port || 6080} — RUNNING` : `Ratan OS VM :${d.novnc_port || 6080} — stopped`;
          $("s-desktop").className = "pill " + (d.vm_running ? "ok" : "warn");
        }
        $("status-out").textContent = d.raw_status || JSON.stringify(d, null, 2);
      } catch (e) {
        $("status-out").textContent = "Error: " + e.message;
      }
    }

    $("btn-refresh").addEventListener("click", loadStatus);
    $("btn-restart-suite").addEventListener("click", async () => {
      const out = $("suite-out");
      out.style.display = "block";
      out.textContent = "Starting/restarting Operation Vajra + RatanSec OS...";
      try {
        const r = await api("/api/suite/restart", {});
        out.textContent = r.output || "Suite restart triggered.";
        setTimeout(loadStatus, 1800);
      } catch (e) { out.textContent = "Error: " + e.message; }
    });
    document.querySelectorAll("[data-boot]").forEach((b) => {
      b.addEventListener("click", async () => {
        b.disabled = true;
        $("ctrl-out").textContent = `Starting ${b.dataset.boot}...`;
        try {
          const r = await api("/api/vm/start", { mode: b.dataset.boot });
          $("ctrl-out").textContent = r.output || "Started.";
          loadStatus();
        } catch (e) { $("ctrl-out").textContent = "Error: " + e.message; }
        finally { b.disabled = false; }
      });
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
    vm_dir = os.environ.get("RATAN_VM_DIR", str(Path.home() / ".ratan-vm"))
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


def probe_local_json(port: int, path: str) -> tuple[bool, dict]:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}{path}", timeout=0.8) as resp:
            if resp.status == 200:
                try:
                    return True, json.loads(resp.read().decode("utf-8", "replace"))
                except json.JSONDecodeError:
                    return True, {}
    except Exception:
        pass
    return False, {}


def suite_services_status() -> dict:
    vajra_port = int(os.environ.get("RATAN_VAJRA_PORT", "8080"))
    ratansec_port = int(os.environ.get("RATAN_RATANSEC_PORT", "8000"))
    v_up, v_data = probe_local_json(vajra_port, "/healthz")
    r_up, r_data = probe_local_json(ratansec_port, "/api/status")
    return {
        "vajra": {"port": vajra_port, "up": v_up, "version": str(v_data.get("version", ""))},
        "ratansec": {"port": ratansec_port, "up": r_up, "auth_required": bool(r_data.get("auth_required", False))},
    }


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
                vm_dir = Path(os.environ.get("RATAN_VM_DIR", str(Path.home() / ".ratan-vm")))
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
                    "services": suite_services_status(),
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
                    iso = Path(os.environ.get("RATAN_VM_DIR", str(Path.home() / ".ratan-vm"))) / ISO_NAME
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

            if path == "/api/suite/restart":
                ws_bin = shutil.which("ratan-workstation")
                if not ws_bin:
                    cand = Path(__file__).resolve().parent.parent / ".devcontainer" / "start-desktop.sh"
                    if not cand.is_file():
                        return self._send_json({"error": "ratan-workstation launcher not found"}, 404)
                    ws_bin = str(cand)
                p = subprocess.run(["bash", ws_bin, "--suite-only"], capture_output=True, text=True, timeout=30, shell=False)
                return self._send_json({"ok": p.returncode == 0, "output": (p.stdout + p.stderr).strip()}, 200 if p.returncode == 0 else 500)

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

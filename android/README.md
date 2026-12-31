# Ratan OS & vmctl Hub Android APK (v2.7.0)

Offline interactive `vmctl v2.7.0` and `ratan-audit v1.4.1` command builder (targeting Ratan OS `v1.7.0`), SHA-256 manifest links (`ratan-os v1.4.1`, `ratan-os-vm v2.4.0`), and direct HTTPS ISO/QCOW2/ZIP download hub.

## Security Hardening
- Strict WebView Content-Security-Policy, `nosniff`, `Referrer-Policy: no-referrer`, HTTPS-only navigation and asset serving, traversal guards, Safe Browsing, and `allowFileAccessFromFileURLs`/`allowUniversalAccessFromFileURLs` disabled.
- `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, and dead exported `ratanoshub://` intent filter removed.
- Edge-to-edge `WindowInsets` handling, progress cleanup on load errors, and explicit `WebView.destroy()` teardown in `onDestroy()`.
- AI chat requires explicit privacy consent, applies a 25s `AbortController` timeout, caps history at 20 turns, preserves failed prompts, handles string/object API errors, and redacts expanded ASI03 secrets (AWS, GitHub, Anthropic, OpenAI/OR, Groq, Hugging Face, Google, DB URIs, Bearer tokens, PEM keys).

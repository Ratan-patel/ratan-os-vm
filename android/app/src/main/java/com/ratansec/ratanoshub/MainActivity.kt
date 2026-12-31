package com.ratansec.ratanoshub

import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.Toast
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import java.io.ByteArrayInputStream

class MainActivity : AppCompatActivity() {

    private lateinit var webView: WebView
    private lateinit var loadingBar: ProgressBar
    private val localHost = "appassets.androidplatform.net"
    private val localEntry = "https://$localHost/assets/web/index.html"
    private val securityHeaders = mapOf(
        "Content-Security-Policy" to (
            "default-src 'self'; " +
                "script-src 'self' 'unsafe-inline'; " +
                "style-src 'self' 'unsafe-inline'; " +
                "img-src 'self' data:; " +
                "font-src 'self'; " +
                "connect-src https://ratan-patel.vercel.app https://free-super-agent-ratan.vercel.app https://text.pollinations.ai https://api.llm7.io; " +
                "object-src 'none'; " +
                "base-uri 'none'; " +
                "form-action 'none'; " +
                "frame-ancestors 'none'"
            ),
        "X-Content-Type-Options" to "nosniff",
        "Referrer-Policy" to "no-referrer"
    )

    @SuppressLint("SetJavaScriptEnabled")
    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#050D09"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val bars = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or
                    WindowInsetsCompat.Type.displayCutout() or
                    WindowInsetsCompat.Type.ime()
            )
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            WindowInsetsCompat.CONSUMED
        }

        loadingBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            isIndeterminate = true
            visibility = android.view.View.GONE
        }

        webView = WebView(this).apply {
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f)
            setBackgroundColor(Color.parseColor("#050D09"))
            settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                allowFileAccess = false
                allowContentAccess = false
                allowFileAccessFromFileURLs = false
                allowUniversalAccessFromFileURLs = false
                javaScriptCanOpenWindowsAutomatically = false
                setSupportMultipleWindows(false)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    safeBrowsingEnabled = true
                }
                mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
                userAgentString = "$userAgentString RatanOsHub/${BuildConfig.VERSION_NAME}"
                setSupportZoom(false)
            }
            addJavascriptInterface(Bridge(), "AndroidBridge")
            webViewClient = object : WebViewClient() {
                override fun shouldInterceptRequest(
                    view: WebView,
                    request: WebResourceRequest
                ): WebResourceResponse? {
                    val uri = request.url
                    if (uri.host.equals(localHost, ignoreCase = true)) {
                        return serveLocalAsset(uri)
                            ?: WebResourceResponse(
                                "text/plain",
                                "UTF-8",
                                404,
                                "Not Found",
                                securityHeaders,
                                ByteArrayInputStream(ByteArray(0))
                            )
                    }
                    return super.shouldInterceptRequest(view, request)
                }

                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    val uri = request.url
                    if (!uri.scheme.equals("https", ignoreCase = true)) {
                        return true
                    }
                    val host = uri.host ?: return true
                    if (host.equals(localHost, ignoreCase = true)) return false
                    return try {
                        startActivity(Intent(Intent.ACTION_VIEW, uri))
                        true
                    } catch (_: Exception) {
                        Toast.makeText(this@MainActivity, "Cannot open link", Toast.LENGTH_SHORT).show()
                        true
                    }
                }

                override fun onPageFinished(view: WebView, url: String) {
                    super.onPageFinished(view, url)
                    loadingBar.visibility = android.view.View.GONE
                }

                override fun onReceivedError(
                    view: WebView,
                    request: WebResourceRequest,
                    error: WebResourceError
                ) {
                    super.onReceivedError(view, request, error)
                    if (request.isForMainFrame) {
                        loadingBar.visibility = android.view.View.GONE
                    }
                }

                override fun onReceivedHttpError(
                    view: WebView,
                    request: WebResourceRequest,
                    errorResponse: WebResourceResponse
                ) {
                    super.onReceivedHttpError(view, request, errorResponse)
                    if (request.isForMainFrame) {
                        loadingBar.visibility = android.view.View.GONE
                    }
                }
            }
            webChromeClient = object : WebChromeClient() {
                override fun onProgressChanged(view: WebView, newProgress: Int) {
                    loadingBar.visibility = if (newProgress in 1..99) android.view.View.VISIBLE else android.view.View.GONE
                }
            }
        }

        root.addView(loadingBar)
        root.addView(webView)
        setContentView(root)

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (webView.canGoBack()) webView.goBack() else finish()
            }
        })

        webView.loadUrl(localEntry)
    }

    override fun onDestroy() {
        if (::webView.isInitialized) {
            (webView.parent as? ViewGroup)?.removeView(webView)
            webView.stopLoading()
            webView.removeJavascriptInterface("AndroidBridge")
            webView.destroy()
        }
        super.onDestroy()
    }

    private fun serveLocalAsset(uri: Uri): WebResourceResponse? {
        if (!uri.scheme.equals("https", ignoreCase = true)) return null
        if (!uri.host.equals(localHost, ignoreCase = true)) return null

        val encodedPath = uri.encodedPath ?: return null
        val encodedLc = encodedPath.lowercase()
        if (encodedLc.contains("\\") ||
            encodedLc.contains("%5c") ||
            encodedLc.contains("%00") ||
            encodedLc.contains("%2e%2e") ||
            encodedLc.contains("%2f") ||
            encodedPath.contains("\u0000")
        ) {
            return null
        }

        val path = uri.path ?: return null
        if (!path.startsWith("/assets/")) return null
        val rel = path.removePrefix("/assets/")
        if (rel.isEmpty() || rel.startsWith("/") || rel.contains("..") || rel.contains("\\") || rel.contains("\u0000")) {
            return null
        }

        val (mime, encoding) = when {
            rel.endsWith(".html", ignoreCase = true) -> "text/html" to "UTF-8"
            rel.endsWith(".js", ignoreCase = true) -> "application/javascript" to "UTF-8"
            rel.endsWith(".css", ignoreCase = true) -> "text/css" to "UTF-8"
            rel.endsWith(".json", ignoreCase = true) -> "application/json" to "UTF-8"
            rel.endsWith(".svg", ignoreCase = true) -> "image/svg+xml" to "UTF-8"
            rel.endsWith(".png", ignoreCase = true) -> "image/png" to null
            rel.endsWith(".ico", ignoreCase = true) -> "image/x-icon" to null
            rel.endsWith(".webp", ignoreCase = true) -> "image/webp" to null
            rel.endsWith(".woff2", ignoreCase = true) -> "font/woff2" to null
            rel.endsWith(".wasm", ignoreCase = true) -> "application/wasm" to null
            else -> "application/octet-stream" to null
        }

        return try {
            val stream = assets.open(rel)
            WebResourceResponse(mime, encoding, 200, "OK", securityHeaders, stream)
        } catch (_: Exception) {
            WebResourceResponse("text/plain", "UTF-8", 404, "Not Found", securityHeaders, ByteArrayInputStream(ByteArray(0)))
        }
    }

    inner class Bridge {
        @JavascriptInterface
        fun copy(text: String) {
            runOnUiThread {
                val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                cm.setPrimaryClip(ClipData.newPlainText("ratansec", text))
                Toast.makeText(this@MainActivity, "Copied to clipboard", Toast.LENGTH_SHORT).show()
            }
        }

        @JavascriptInterface
        fun openUrl(url: String) {
            runOnUiThread {
                val uri = try {
                    Uri.parse(url)
                } catch (_: Exception) {
                    null
                }
                if (uri == null || !uri.scheme.equals("https", ignoreCase = true) || uri.host.isNullOrBlank()) {
                    Toast.makeText(this@MainActivity, "Blocked non-HTTPS link", Toast.LENGTH_SHORT).show()
                    return@runOnUiThread
                }
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, uri))
                } catch (_: Exception) {
                    Toast.makeText(this@MainActivity, "Cannot open link", Toast.LENGTH_SHORT).show()
                }
            }
        }

        @JavascriptInterface
        fun version(): String = BuildConfig.VERSION_NAME
    }
}

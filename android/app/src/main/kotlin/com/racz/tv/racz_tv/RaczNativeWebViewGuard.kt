package com.racz.tv.racz_tv

import android.net.Uri
import android.util.Log
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import com.pichillilorenzo.flutter_inappwebview_android.webview.in_app_webview.InAppWebView
import com.pichillilorenzo.flutter_inappwebview_android.webview.in_app_webview.InAppWebViewClient
import com.pichillilorenzo.flutter_inappwebview_android.webview.in_app_webview.InAppWebViewClientCompat
import java.io.ByteArrayInputStream
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/**
 * Evaluates WebView subresource requests natively on the WebView IO thread so
 * video segments never incur a Dart MethodChannel round-trip.
 *
 * Security policy:
 * - Blocks third-party scripts, iframes, documents, downloads, and ad/ClickFix
 *   hosts/TLDs by default.
 * - Never allows a request merely because of its file extension or `/vd/` path.
 */
object RaczNativeWebViewGuard {
    private const val TAG = "VidyGuardNative"

    private val allowedFirstPartyAndInfraHosts = setOf(
        "localhost",
        "vidy.st",
        "ddos-guard.net",
    )

    private val streamApiHosts = setOf(
        "wecollege.net",
    )

    private val blockedAdHosts = setOf(
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "popads.net",
        "popcash.net",
        "propellerads.com",
        "adsterra.com",
        "exoclick.com",
        "juicyads.com",
        "trafficjunky.net",
        "gurlleviter.cyou",
    )

    private val suspiciousAdTlds = setOf(
        ".cfd",
        ".rest",
        ".cyou",
    )

    private val downloadExtensions = setOf(
        ".apk", ".xapk", ".apks", ".exe", ".msi", ".dmg", ".pkg",
        ".bat", ".cmd", ".ps1", ".vbs", ".sh", ".deb", ".rpm",
        ".ipa", ".zip", ".rar", ".7z", ".tar", ".gz",
    )

    private val scriptOrDocExtensions = setOf(
        ".js", ".mjs", ".cjs", ".html", ".htm", ".php", ".asp", ".aspx", ".jsp",
    )

    private val blockedFetchDests = setOf(
        "script", "iframe", "frame", "fencedframe", "document",
        "object", "embed", "worker", "sharedworker", "serviceworker",
    )

    private val verifiedStreamHosts: MutableSet<String> = ConcurrentHashMap.newKeySet()

    fun resetSessionHosts() {
        verifiedStreamHosts.clear()
    }

    fun allowStreamHost(host: String) {
        val clean = host.trim().lowercase(Locale.US)
        if (clean.isEmpty()) return
        if (matchesAnyDomain(clean, blockedAdHosts)) return
        if (suspiciousAdTlds.any { clean.endsWith(it) }) return
        verifiedStreamHosts.add(clean)
    }

    fun evaluateRequest(request: WebResourceRequest): WebResourceResponse? {
        val uri = request.url ?: return blocked("null_uri", null, request.isForMainFrame)
        val rawLower = uri.toString().trim().lowercase(Locale.US)
        if (rawLower == "about:blank") return null

        val scheme = uri.scheme?.lowercase(Locale.US) ?: ""
        val isMainFrame = request.isForMainFrame
        if (scheme == "data" || scheme == "blob") {
            if (!isMainFrame &&
                !rawLower.startsWith("data:text/html") &&
                !rawLower.contains("javascript")
            ) {
                return null
            }
            return blocked("non_http_scheme", uri, isMainFrame)
        }

        if (scheme != "https" && scheme != "http") {
            return blocked("non_http_scheme", uri, isMainFrame)
        }

        val host = uri.host?.lowercase(Locale.US) ?: ""
        if (host.isEmpty()) return blocked("empty_host", uri, isMainFrame)
        if (scheme == "http" && host != "localhost") {
            return blocked("insecure_http", uri, isMainFrame)
        }

        if (matchesAnyDomain(host, blockedAdHosts) ||
            suspiciousAdTlds.any { host.endsWith(it) }
        ) {
            return blocked("ad_host", uri, isMainFrame)
        }

        val pathLower = (uri.path ?: "").lowercase(Locale.US)
        if (downloadExtensions.any { pathLower.endsWith(it) }) {
            return blocked("download_blocked", uri, isMainFrame)
        }
        if (pathLower.endsWith("/nrone")) {
            return blocked("ad_beacon_nrone", uri, isMainFrame)
        }

        // First-party vidy.st (except ad loader vidy.js) and required DDoS-Guard/localhost.
        if (matchesAnyDomain(host, setOf("vidy.st"))) {
            if (pathLower == "/scripts/vidy.js" || pathLower.endsWith("/vidy.js")) {
                return blocked("ad_loader_script", uri, isMainFrame)
            }
            return null
        }
        if (matchesAnyDomain(host, allowedFirstPartyAndInfraHosts)) {
            return null
        }

        if (isMainFrame) {
            return blocked("external_main_frame", uri, true)
        }

        val headers = request.requestHeaders
        val dest = headerValue(headers, "sec-fetch-dest")?.lowercase(Locale.US) ?: ""
        val accept = headerValue(headers, "accept")?.lowercase(Locale.US) ?: ""
        val origin = headerValue(headers, "origin")?.lowercase(Locale.US) ?: ""
        val referer = headerValue(headers, "referer")?.lowercase(Locale.US) ?: ""

        if (blockedFetchDests.contains(dest) ||
            scriptOrDocExtensions.any { pathLower.endsWith(it) } ||
            accept.contains("javascript") ||
            accept.contains("text/html") ||
            accept.contains("application/xhtml")
        ) {
            return blocked("third_party_script_or_doc(dest=$dest)", uri, false)
        }

        // Metadata/source APIs called from vidy.st.
        if (matchesAnyDomain(host, streamApiHosts) && isFromVidyContext(origin, referer)) {
            return null
        }

        // Backdrop/poster images from TMDB when explicitly requested as image by vidy.st.
        if (host == "image.tmdb.org" &&
            isFromVidyContext(origin, referer) &&
            (dest == "image" || accept.contains("image/"))
        ) {
            return null
        }

        // Stream CDN requests: permitted ONLY if host was verified from vidy's stream API/playlist
        // OR the fetch/XHR originates explicitly from vidy.st's CORS origin (which `<script>`
        // / `<iframe>` / `<img>` tags do not attach). Never matched by extension or `/vd/` alone.
        val isVidyOrigin = origin == "https://www.vidy.st" || origin == "https://vidy.st"
        if (verifiedStreamHosts.contains(host) && isFromVidyContext(origin, referer)) {
            return null
        }
        if (isVidyOrigin && isFromVidyContext(origin, referer)) {
            return null
        }
        if ((dest == "video" || dest == "audio" || dest == "track") &&
            isFromVidyContext(origin, referer)
        ) {
            return null
        }

        return blocked("third_party_blocked(origin=$origin,accept=$accept)", uri, false)
    }

    private fun isFromVidyContext(origin: String, referer: String): Boolean {
        val refererOk = referer.startsWith("https://www.vidy.st/") ||
            referer == "https://www.vidy.st" ||
            referer.startsWith("https://vidy.st/") ||
            referer == "https://vidy.st"
        val originOk = origin.isEmpty() ||
            origin == "https://www.vidy.st" ||
            origin == "https://vidy.st"
        return originOk && (refererOk || origin.isNotEmpty())
    }

    private fun matchesAnyDomain(host: String, domains: Set<String>): Boolean {
        for (domain in domains) {
            if (host == domain || host.endsWith(".$domain")) return true
        }
        return false
    }

    private fun headerValue(headers: Map<String, String>?, name: String): String? {
        if (headers == null || headers.isEmpty()) return null
        headers[name]?.let { return it }
        for ((k, v) in headers) {
            if (k.equals(name, ignoreCase = true)) return v
        }
        return null
    }

    private fun blocked(reason: String, uri: Uri?, isMainFrame: Boolean): WebResourceResponse {
        Log.i(TAG, "Blocked ($reason, main=$isMainFrame): ${uri?.toString() ?: "null"}")
        return WebResourceResponse(
            "text/plain",
            "utf-8",
            403,
            "Blocked",
            emptyMap(),
            ByteArrayInputStream(ByteArray(0)),
        )
    }

    fun attachTo(webView: InAppWebView) {
        resetSessionHosts()
        webView.addJavascriptInterface(StreamHostBridge(), "__raczNativeGuard")
        if (webView.inAppWebViewClientCompat != null &&
            webView.inAppWebViewClientCompat !is RaczGuardWebViewClientCompat
        ) {
            val wrapped = RaczGuardWebViewClientCompat()
            webView.inAppWebViewClientCompat?.dispose()
            webView.inAppWebViewClientCompat = wrapped
            webView.webViewClient = wrapped
        } else if (webView.inAppWebViewClient != null &&
            webView.inAppWebViewClient !is RaczGuardWebViewClient
        ) {
            val wrapped = RaczGuardWebViewClient()
            webView.inAppWebViewClient?.dispose()
            webView.inAppWebViewClient = wrapped
            webView.webViewClient = wrapped
        }
    }

    private class StreamHostBridge {
        @JavascriptInterface
        fun allowStreamHosts(hostsCsv: String?) {
            if (hostsCsv.isNullOrBlank()) return
            for (part in hostsCsv.split(',')) {
                allowStreamHost(part)
            }
        }
    }

    private class RaczGuardWebViewClientCompat : InAppWebViewClientCompat(null) {
        override fun shouldInterceptRequest(
            view: WebView,
            request: WebResourceRequest,
        ): WebResourceResponse? {
            return evaluateRequest(request) ?: super.shouldInterceptRequest(view, request)
        }
    }

    private class RaczGuardWebViewClient : InAppWebViewClient(null) {
        override fun shouldInterceptRequest(
            view: WebView,
            request: WebResourceRequest,
        ): WebResourceResponse? {
            return evaluateRequest(request) ?: super.shouldInterceptRequest(view, request)
        }
    }
}

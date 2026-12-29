package ru.pixdev.labid

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.Color
import android.view.View
import android.view.ViewGroup
import android.webkit.*
import android.widget.LinearLayout
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

/**
 * One standalone official VK page per challenge. There is no ID storage, WebAppData,
 * host session, account bridge, URL override or ability to request an SMS from JS.
 */
internal class CaptchaPage(private val ui: Screens, private val url: String) {
    private val result = CompletableDeferred<String>()
    private var started = false
    private var closed = false

    @SuppressLint("SetJavaScriptEnabled")
    suspend fun show(): String {
        currentCoroutineContext().ensureActive()
        if (!captchaUrl(url) || ui.concealed) fail(Failure.CAPTCHA_CANCEL)
        val assets = ui.root.context.assets
        val adapter = withContext(Dispatchers.IO) {
            assets.open("captcha-bridge.js").bufferedReader().use { it.readText() }
        }
        val view = WebView(ui.root.context)
        try {
            view.setBackgroundColor(Color.BLACK)
            view.isSaveEnabled = false
            view.importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
            view.settings.apply {
                javaScriptEnabled = true
                allowFileAccess = false
                allowContentAccess = false
                domStorageEnabled = false
                mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
                cacheMode = WebSettings.LOAD_NO_CACHE
                setSupportMultipleWindows(true)
                javaScriptCanOpenWindowsAutomatically = false
            }
            CookieManager.getInstance().setAcceptCookie(false)
            WebView.setWebContentsDebuggingEnabled(false)
            view.webChromeClient = object : WebChromeClient() {
                override fun onConsoleMessage(message: ConsoleMessage) = true
            }
            view.webViewClient = client
            val origins = setOf(CAPTCHA_ORIGIN)
            if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
                WebViewCompat.addWebMessageListener(view, "labVkResult", origins) { source, message, origin, main, _ ->
                    if (source !== view || !main || origin.toString() != CAPTCHA_ORIGIN ||
                        !started || closed || result.isCompleted || ui.concealed) return@addWebMessageListener
                    val raw = runCatching { message.data }.getOrNull() ?: return@addWebMessageListener
                    try { result.complete(captchaResult(raw, origin.toString(), main, view.url, url)) }
                    catch (e: LabError) { result.completeExceptionally(e) }
                }
            } else fail(Failure.WEBVIEW)
            if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                WebViewCompat.addDocumentStartJavaScript(view, adapter, origins)
            } else fail(Failure.WEBVIEW)
            ui.show(ui.column().apply {
                addView(ui.line().apply {
                    setPadding(ui.dp(16), ui.dp(8), ui.dp(12), ui.dp(8))
                    addView(ui.text("Проверка VK", 20, medium = true), LinearLayout.LayoutParams(0, WRAP, 1f))
                    addView(ui.button("Отменить", false) { reject(Failure.CAPTCHA_CANCEL) })
                })
                addView(view, LinearLayout.LayoutParams(MATCH, 0, 1f))
            })
            view.loadUrl(url)
            return result.await()
        } finally {
            closed = true
            result.cancel()
            (view.parent as? ViewGroup)?.removeView(view)
            view.stopLoading()
            view.destroy()
        }
    }

    private fun reject(reason: Failure = Failure.CAPTCHA) {
        if (!closed) result.completeExceptionally(LabError(reason))
    }

    private val client = object : WebViewClient() {
        override fun onPageStarted(view: WebView, page: String, icon: Bitmap?) {
            if (started || page != url) {
                view.stopLoading()
                reject(Failure.DENIED)
            } else started = true
        }

        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            if (request.isForMainFrame) reject(Failure.DENIED)
            return true
        }

        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
            if (request.url.scheme == "https" &&
                (!request.isForMainFrame || (request.url.toString() == url && request.method == "GET"))) return null
            return WebResourceResponse("text/plain", "utf-8", 403, "Blocked", emptyMap(), null)
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame) reject()
        }

        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
            if (request.isForMainFrame) reject()
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            reject()
            return true
        }
    }
}

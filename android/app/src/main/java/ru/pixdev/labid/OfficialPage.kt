package ru.pixdev.labid

import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.graphics.Color
import android.net.Uri
import androidx.core.net.toUri
import android.view.HapticFeedbackConstants
import android.view.ViewGroup
import android.webkit.*
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject
import java.util.UUID

/** An origin-restricted message listener is required. No addJavascriptInterface fallback. */
internal class OfficialPage(
    private val host: Activity,
    parent: CoroutineScope,
    private val vault: Vault,
    private val unlock: Unlock,
    private val session: MaxSession,
    private val launch: Launch,
    private val log: Audit,
    private val notify: (String) -> Unit,
    private val finish: (Failure?) -> Unit,
) {
    private val account = requireNotNull(vault.account)
    private val page = UUID.randomUUID().toString()
    private val scope = CoroutineScope(parent.coroutineContext + SupervisorJob(parent.coroutineContext[Job]))
    private val pending = mutableMapOf<Int, Job>()
    private val writes = Mutex()
    private var last = 0
    private var backEnabled = false
    private var web: WebView? = null
    private var started = false

    @SuppressLint("SetJavaScriptEnabled")
    suspend fun open(destination: String?): WebView {
        val script = withContext(Dispatchers.IO) {
            fun asset(name: String) = host.assets.open(name).bufferedReader().use { it.readText() }
            val bridge = asset("native-bridge.js")
                .replace("window.webkit.messageHandlers.lab.postMessage(", "sendToLab(")
            """
            (() => {
              if (window !== window.top || location.origin !== '$ORIGIN') return;
              window.__labPageNonce = '$page';
              window.__labStorageSeed = JSON.parse(${JSONObject.quote(vault.webSeed())});
              ${asset("android-storage.js")}
              ${asset("native-storage.js")}
              $bridge
            })();
            """.trimIndent()
        }
        val view = WebView(host)
        web = view
        view.setBackgroundColor(Color.BLACK)
        view.isSaveEnabled = false
        view.importantForAutofill = WebView.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        view.settings.apply {
            javaScriptEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            domStorageEnabled = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            cacheMode = WebSettings.LOAD_NO_CACHE
            setSupportMultipleWindows(false)
        }
        CookieManager.getInstance().setAcceptCookie(false)
        WebView.setWebContentsDebuggingEnabled(false)
        view.webChromeClient = object : WebChromeClient() {
            override fun onConsoleMessage(consoleMessage: ConsoleMessage) = true
        }
        val origins = setOf(ORIGIN)
        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            WebViewCompat.addWebMessageListener(view, "labAndroid", origins) { from, message, origin, main, _ ->
                if (from === web && main && origin.toString() == ORIGIN && started && vault.account == account) {
                    val text = runCatching { message.data }.getOrNull()
                    if (text != null && text.length <= 3_000_000) receive(text)
                }
            }
        } else fail(Failure.WEBVIEW)
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addDocumentStartJavaScript(view, script, origins)
        } else fail(Failure.WEBVIEW)
        view.webViewClient = object : WebViewClient() {
            override fun onPageStarted(v: WebView, url: String, icon: android.graphics.Bitmap?) {
                if (started || !official(url.toUri())) {
                    started = false
                    scope.cancel()
                    v.stopLoading()
                    v.post { if (web === v) finish(Failure.PAGE) }
                } else started = true
            }

            override fun shouldOverrideUrlLoading(v: WebView, request: WebResourceRequest): Boolean {
                if (request.isForMainFrame && request.hasGesture()) notify("Внешние переходы в этой версии недоступны.")
                return true
            }

            override fun shouldInterceptRequest(v: WebView, request: WebResourceRequest): WebResourceResponse? {
                // All ID API requests must go through the checked native dispatcher.
                if (request.method == "GET" && official(request.url) &&
                    request.url.path?.startsWith("/api/") == false) return null
                return WebResourceResponse("text/plain", "utf-8", 403, "Blocked", emptyMap(), null)
            }

            override fun onReceivedError(v: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (v === web && request.isForMainFrame) finish(Failure.PAGE)
            }

            override fun onReceivedHttpError(v: WebView, request: WebResourceRequest, errorResponse: WebResourceResponse) {
                if (v === web && request.isForMainFrame) finish(Failure.PAGE)
            }

            override fun onRenderProcessGone(v: WebView, detail: RenderProcessGoneDetail): Boolean {
                if (v === web) finish(Failure.PAGE)
                return true
            }

            override fun onPageFinished(v: WebView, url: String) {
                if (v !== web || !official(url.toUri())) return
                v.clearHistory()
                if (destination != null) {
                    v.evaluateJavascript("window.__labOpenDocument?.(${JSONObject.quote(destination)})", null)
                }
            }
        }
        log.event(Audit.Event.WEB)
        view.loadUrl(launch.url)
        return view
    }

    private fun official(uri: Uri) = uri.scheme == "https" && uri.encodedAuthority == "digital-id.max.ru"

    private fun receive(raw: String) {
        val message = runCatching { JSONObject(raw) }.getOrNull() ?: return
        if (message.optString("page") != page) return
        val args = message.optJSONObject("args") ?: return
        val id = message.optInt("id", -1)
        val action = message.optString("action")
        if (action == "cancelRequest") {
            pending.remove(args.optInt("id"))?.cancel()
            return
        }
        if (action == "navigation" && args.optString("status") == "unavailable") {
            notify("Откройте нужный документ в меню MAX.")
            return
        }
        if (id <= last || pending.size >= 32) return
        last = id
        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                val result = when (action) {
                    "localStorage" -> writes.withLock { vault.storage(account, "web", "SaveKey", args) }
                    "http" -> {
                        if (args.optString("method").equals("DELETE", true)) {
                            notify("Удаление профиля в этой версии заблокировано.")
                            fail(Failure.DENIED)
                        }
                        idRequest(args, launch, log)
                    }
                    "bridge" -> bridge(args.getString("type"), args.getJSONObject("args"))
                    else -> fail(Failure.DENIED)
                }
                ensureActive()
                reply(id, result, null)
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                if (e is LabError && e.reason == Failure.STORE) notify(Failure.STORE.description)
                reply(id, null, if (args.optString("type") == "WebAppBiometryRequestAuth" && !vault.hasBiometry)
                    "biometry_token_not_found" else "request_denied")
            } finally { pending.remove(id) }
        }
        pending[id] = job
        job.start()
    }

    private fun reply(id: Int, result: JSONObject?, error: String?) {
        if (vault.account != account || !scope.isActive) return
        val value = result?.let { "JSON.parse(${JSONObject.quote(it.toString())})" } ?: "null"
        val errorValue = error?.let { JSONObject.quote(it) } ?: "null"
        web?.evaluateJavascript("window.__labReply?.($id,$value,$errorValue,'$page')", null)
    }

    private suspend fun bridge(type: String, args: JSONObject): JSONObject = when {
        type.startsWith("WebAppBiometry") -> unlock.handle(scope, type.removePrefix("WebAppBiometry"), args)
        type.startsWith("WebAppSecureStorage") || type.startsWith("WebAppDeviceStorage") -> writes.withLock {
            vault.storage(account, if ("Secure" in type) "secure" else "device", type.substringAfter("Storage"), args)
        }
        type == "WebAppSetupBackButton" -> { backEnabled = args.optBoolean("isVisible"); JSONObject() }
        type == "WebAppGetLaunchContext" -> JSONObject().put("entryPoint", "default")
        type == "WebAppNfcGetInfo" -> JSONObject().put("available", false).put("enabled", false).put("accessRevoked", false)
        type == "WebAppRequestPhone" -> {
            consent()
            val response = session.request(106, mapOf("botId" to BOT))
            JSONObject().put("phone", response.text("phone")).put("hash", response.text("hash"))
                .put("authDate", requireNotNull(response["authDate"] as? Number))
        }
        type == "WebAppSetupSwipesBehavior" -> JSONObject().put("allowVerticalSwipes", args.optBoolean("allowVerticalSwipes"))
        type.startsWith("WebAppHapticFeedback") -> {
            web?.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY); JSONObject()
        }
        type == "WebAppClose" -> { web?.post { if (scope.isActive) finish(null) }; JSONObject() }
        else -> {
            if (type in setOf("WebAppOpenLink", "WebAppOpenMaxLink")) notify("Переходы к Госуслугам пока недоступны.")
            JSONObject().put("error", JSONObject().put("code", "client.unsupported_method.unsupported_method"))
        }
    }

    private suspend fun consent() = suspendCancellableCoroutine<Unit> { continuation ->
        fun cancel() {
            if (continuation.isActive) continuation.resumeWith(Result.failure(LabError(Failure.DENIED)))
        }
        val dialog = AlertDialog.Builder(host).setTitle("Передать номер телефона?")
            .setMessage("Цифровой ID получит номер из вашего профиля MAX.")
            .setNegativeButton("Отмена") { _, _ -> cancel() }
            .setOnCancelListener { cancel() }
            .setPositiveButton("Передать") { _, _ ->
                if (continuation.isActive) continuation.resumeWith(Result.success(Unit))
            }.show()
        continuation.invokeOnCancellation { host.runOnUiThread { dialog.dismiss() } }
    }

    fun back() {
        if (backEnabled) web?.evaluateJavascript("window.WebApp?.receiveEvent('WebAppBackButtonPressed',{})", null)
        else finish(null)
    }

    fun close() {
        scope.cancel()
        val view = web ?: return
        web = null
        (view.parent as? ViewGroup)?.removeView(view)
        view.stopLoading()
        view.destroy()
    }
}

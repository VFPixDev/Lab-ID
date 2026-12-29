package ru.pixdev.labid

import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.net.URI

internal const val CAPTCHA_ORIGIN = "https://id.vk.ru"
internal const val CAPTCHA_PATH = "/not_robot_captcha"
private const val CAPTCHA_LIFETIME = 300_000L

internal fun captchaUrl(raw: String): Boolean {
    if (raw.length !in 1..16_384 || raw.any { it.code !in 33..126 }) return false
    val uri = runCatching { URI(raw) }.getOrNull() ?: return false
    return uri.scheme == "https" && uri.rawAuthority == "id.vk.ru" && uri.rawPath == CAPTCHA_PATH &&
        !uri.rawQuery.isNullOrBlank() && uri.rawFragment == null
}

internal fun captchaResult(raw: String, origin: String, mainFrame: Boolean, current: String?, expected: String): String {
    if (!mainFrame || origin != CAPTCHA_ORIGIN || current != expected || !captchaUrl(expected)) fail(Failure.DENIED)
    if (raw.length !in 1..32_768) fail(Failure.CAPTCHA)
    val payload = runCatching { JSONObject(raw) }.getOrNull() ?: fail(Failure.CAPTCHA)
    return when (payload.opt("action")) {
        "close" -> fail(Failure.CAPTCHA_CANCEL)
        "expired" -> fail(Failure.EXPIRED)
        "result" -> requireCaptchaToken(payload.opt("token") as? String)
        else -> fail(Failure.CAPTCHA)
    }
}

private fun requireCaptchaToken(token: String?): String {
    if (token == null || token.length !in 1..16_384 ||
        token.any { it.isWhitespace() || it.isISOControl() }) fail(Failure.CAPTCHA)
    return token
}

internal class CodeChallenge(val token: String, val length: Int, val retryAt: Long, val expires: Long) {
    companion object {
        fun parse(result: Map<*, *>, now: Long): CodeChallenge {
            if (result["callOutParams"] != null) fail(Failure.CALL_OUT)
            val length = when (val encoded = result["codeLength"]) {
                null -> 6.0
                is Number -> encoded.toDouble()
                else -> fail(Failure.FORMAT)
            }
            if (length !in 4.0..8.0 || length != length.toInt().toDouble()) fail(Failure.FORMAT)
            val delayMs = (result["altActionDuration"] as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: 60_000.0
            val wait = kotlin.math.ceil(delayMs / 1000).toLong().coerceIn(1, 600) * 1000
            return CodeChallenge(result.text("token"), length.toInt(), now + wait, now + 600_000L)
        }
    }
}

/** A single user action, socket, phone and optional VK check. No automatic resend loop. */
internal suspend fun requestPhoneCode(
    phone: String,
    resend: Boolean,
    now: () -> Long,
    request: suspend (Int, Fields) -> Map<*, *>,
    verify: suspend (String) -> String
): CodeChallenge {
    val fields = mapOf("phone" to phone, "type" to if (resend) "RESEND" else "START_AUTH", "language" to "ru")
    val result = try {
        request(17, fields)
    } catch (e: LabError) {
        if (e.reason != Failure.CAPTCHA) throw e
        currentCoroutineContext().ensureActive()
        val began = now()
        val token = withTimeoutOrNull(CAPTCHA_LIFETIME) {
            val link = request(224, mapOf("source" to "auth", "identifier" to phone))["link"] as? String
            if (link == null || !captchaUrl(link)) fail(Failure.DENIED)
            if (now() - began !in 0 until CAPTCHA_LIFETIME) fail(Failure.EXPIRED)
            requireCaptchaToken(verify(link))
        } ?: fail(Failure.EXPIRED)
        currentCoroutineContext().ensureActive()
        if (now() - began !in 0 until CAPTCHA_LIFETIME) fail(Failure.EXPIRED)
        request(17, fields + ("captchaToken" to token))
    }
    return CodeChallenge.parse(result, now())
}

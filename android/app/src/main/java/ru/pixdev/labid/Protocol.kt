package ru.pixdev.labid

import org.json.JSONObject
import java.net.URI
import java.net.URLDecoder
import java.util.Base64

internal const val ORIGIN = "https://digital-id.max.ru"
internal const val BOT = 8250447
internal const val MAX_VERSION = "26.12.10"

internal enum class Failure(val description: String) {
    CONNECTION("Не удалось связаться с MAX. Проверьте сеть и повторите попытку."),
    REVOKED("MAX отозвал вход или срок сессии истёк. Войдите заново."),
    CAPTCHA("MAX не подтвердил проверку. Повторите попытку или войдите по QR-коду."),
    CAPTCHA_CANCEL("Проверка отменена. Нажмите «Получить код», чтобы начать заново."),
    CALL_OUT("MAX запросил подтверждение звонком. Войдите по QR-коду."),
    CODE("Неверный код подтверждения."),
    PASSWORD("Неверный пароль MAX."),
    REJECTED("MAX не подтвердил запрос. Повторите попытку."),
    EXPIRED("Срок подтверждения истёк. Начните заново."),
    FORMAT("Ответ MAX имеет неподдерживаемый формат."),
    MISMATCH("Номера телефона в MAX и Госуслугах не совпадают."),
    LINK("MAX отклонил привязку Цифрового ID."),
    STORE("Не удалось открыть защищённое хранилище. Повторите после разблокировки телефона."),
    WEBVIEW("Обновите Android System WebView для безопасного открытия ID."),
    PAGE("Не удалось загрузить Цифровой ID. Проверьте подключение и повторите попытку."),
    LOCKED("Для доступа подтвердите личность в системном окне Android."),
    SCREEN_LOCK("Для доступа к Lab ID настройте блокировку экрана в Android."),
    QR("Не удалось получить QR-код. Проверьте сеть или откройте ID в MAX."),
    SETUP("Завершите настройку Цифрового ID на этом устройстве в оригинальном интерфейсе MAX."),
    DENIED("Действие недоступно в этой версии."),
    LOGIN_TOKEN("MAX не принял токен входа. Если ошибка повторится, войдите заново."),
    LOGIN_BLOCKED("MAX заблокировал вход. Обратитесь в поддержку MAX."),
    LOGIN_FLOOD("Слишком много попыток входа в MAX. Попробуйте позже."),
    LOGIN_UNKNOWN_USER("MAX не нашёл пользователя. Проверьте аккаунт в MAX."),
    LOGIN_UNAVAILABLE("Сервис входа MAX временно недоступен. Попробуйте позже."),
    SAVE_LOGIN("Не удалось сохранить вход в защищённом хранилище. Повторите попытку.")
}

internal class LabError(val reason: Failure) : Exception(reason.name)
internal fun fail(reason: Failure): Nothing = throw LabError(reason)
internal fun Map<*, *>.value(key: String) = this[key] as? Map<*, *> ?: emptyMap<Any, Any>()
internal fun Map<*, *>.text(key: String, max: Int = 8192) =
    (this[key] as? String)?.takeIf { it.isNotBlank() && it.length <= max } ?: fail(Failure.FORMAT)

internal fun Packet.result(): Map<*, *> {
    val result = payload as? Map<*, *> ?: emptyMap<Any, Any>()
    if (cmd != 1 || result["error"] != null || result["status"] == "failed") fail(refusal(result, opcode))
    if (opcode == 19 && payload !is Map<*, *>) fail(Failure.FORMAT)
    return result
}

internal fun refusal(data: Map<*, *>, opcode: Int = 0): Failure {
    val code = data.value("error")["code"] ?: data["error"] ?: data["code"]
    if (opcode == 19) when (code) {
        "login.token" -> return Failure.LOGIN_TOKEN
        "login.blocked" -> return Failure.LOGIN_BLOCKED
        "login.flood" -> return Failure.LOGIN_FLOOD
        "user.not.found" -> return Failure.LOGIN_UNKNOWN_USER
        "service.unavailable" -> return Failure.LOGIN_UNAVAILABLE
    }
    return when (code) {
        "captcha.validation-failed" -> Failure.CAPTCHA
        "auth.session-revoked", "auth.token-expired" -> Failure.REVOKED
        "password2fa.wrong" -> Failure.PASSWORD
        "auth.code-invalid" -> Failure.CODE
        else -> Failure.REJECTED
    }
}

internal fun loginPayload(token: String): Fields = mapOf(
    "token" to token, "chatsCount" to 0, "interactive" to false, "chatsSync" to 0,
    "contactsSync" to 0, "presenceSync" to -1, "draftsSync" to -1
)

internal class Challenge(val track: String, val url: String, val deadline: Long, val interval: Long) {
    fun check(now: Long) {
        if (now >= deadline) fail(Failure.EXPIRED)
    }

    companion object {
        fun parse(fields: Map<*, *>, began: Long): Challenge {
            val url = fields.text("qrLink")
            val target = URI(url)
            require(target.scheme == "https" && target.rawAuthority == "max.ru" && target.rawFragment == null)
            require(target.rawPath == "/:auth" || target.rawPath.startsWith("/:auth/"))
            require(target.normalize() == target && '%' !in target.rawPath)
            val ttl = (fields["ttl"] as? Number)?.toDouble() ?: fail(Failure.FORMAT)
            require(ttl.isFinite() && ttl >= 1)
            val poll = ((fields["pollingInterval"] ?: fields["pollInterval"]) as? Number)?.toLong()
            return Challenge(fields.text("trackId"), url, began + minOf(600000L, ttl.toLong()),
                (poll?.takeIf { it > 0 } ?: 3000L).coerceIn(1000L, 10000L))
        }

        fun confirmed(result: Map<*, *>): Boolean {
            if ("error" in result) return false
            val available = result.value("status")["loginAvailable"]
            return available == true || (available is Number && available.toDouble() == 1.0)
        }
    }
}

internal class Launch(val url: String, val signedData: String) {
    companion object {
        private fun decode(s: String) = URLDecoder.decode(s.replace("+", "%2B"), "UTF-8")
        private fun rejectBusinessError(value: String?) {
            if (value == null) return
            val code = if (value.startsWith("ERROR_")) value else runCatching {
                val json = Base64.getDecoder().decode(value.replace('-', '+').replace('_', '/'))
                JSONObject(String(json, Charsets.UTF_8)).optString("guError")
            }.getOrNull()
            if (code == "ERROR_PHONE_MISMATCH") fail(Failure.MISMATCH)
            if (!code.isNullOrBlank()) fail(Failure.LINK)
        }

        fun parse(fields: Map<*, *>): Launch {
            rejectBusinessError(fields["startParam"] as? String)
            val raw = fields.text("url", 512 * 1024)
            val uri = URI(raw)
            require(uri.scheme == "https" && uri.rawAuthority == "digital-id.max.ru")
            val fragment = requireNotNull(uri.rawFragment).split('&').groupBy { decode(it.substringBefore('=')) }
            require(fragment.values.all { it.size == 1 })
            val data = decode(fragment.getValue("WebAppData").single().substringAfter('=', ""))
            require(data.isNotBlank() && data.all { it.code in 32..126 })
            require(data.count { it == '&' } <= 128)
            require(!Regex("%(?![a-fA-F0-9]{2})").containsMatchIn(data))
            var start: String? = null
            for (field in data.split('&')) {
                val index = field.indexOf('=')
                require(index > 0)
                val key = decode(field.substring(0, index))
                if (key == "start_param") {
                    require(start == null)
                    start = decode(field.substring(index + 1))
                }
            }
            rejectBusinessError(start)
            // Keep the original fragment bytes for all signed values.
            val keep = fragment.filterKeys { it !in setOf("WebAppPlatform", "WebAppDeviceName", "WebAppVersion") }
            val suffix = "WebAppPlatform=android&WebAppDeviceName=Lab%20ID&WebAppVersion=$MAX_VERSION"
            return Launch(raw.substringBefore('#') + "#" + keep.values.flatten().joinToString("&") + "&" + suffix, data)
        }
    }
}

internal fun allowedRequest(uri: URI, method: String): Boolean {
    if (method != "GET" && method != "POST") return false
    if (uri.scheme != "https" || uri.rawFragment != null || uri.normalize() != uri) return false
    val path = uri.rawPath ?: return false
    if (!Regex("/[a-zA-Z0-9._~/-]+").matches(path)) return false
    if (uri.rawAuthority !in setOf("ext-api.max.ru", "ext-api2.max.ru")) return false
    if ("delete-profile" in path.lowercase()) return false
    return path == "/digital-id-verify-photo" || Regex("^/v[234](\\.[0-9]+)?/digital-id/").containsMatchIn(path)
}

internal fun normalizePhone(input: String): String? {
    if (input.any { it !in "0123456789 ()+-" }) return null
    val digits = input.filter(Char::isDigit)
    val part = when {
        digits.length == 10 -> digits
        digits.length == 11 && digits[0] in "78" -> digits.drop(1)
        else -> return null
    }
    return "+7$part"
}

internal fun idData(response: JSONObject): JSONObject {
    if (response.opt("status") != 200) fail(Failure.QR)
    val body = JSONObject(response.getString("body"))
    if (body.opt("status") != "success") fail(Failure.QR)
    return body.optJSONObject("data") ?: fail(Failure.QR)
}

internal fun storedValue(raw: String?, now: Long = System.currentTimeMillis()): Any? {
    if (raw == null) return null
    val data = runCatching { org.json.JSONTokener(raw).nextValue() }.getOrNull()
    if (data !is JSONObject) return data
    val created = (data.opt("timestamp") as? Number)?.toLong() ?: return null
    val ttl = if (data.isNull("ttl")) 0 else (data.opt("ttl") as? Number)?.toLong() ?: return null
    if (created <= 0 || ttl < 0 || ttl > 0 && (now < created || now - created > ttl)) return null
    return data.opt("data")
}

internal fun isBound(security: JSONObject, device: String, stamp: Any?): Boolean {
    if (device.isBlank() || device != security.opt("device_id")) return false
    val valid = when (stamp) {
        is Number -> stamp.toDouble().isFinite() && stamp.toDouble() > 0
        is String -> stamp.isNotBlank() && stamp.length <= 512
        else -> false
    }
    if (!valid || stamp != security.opt("timestamp")) return false
    fun number(name: String, default: Double): Double {
        if (security.isNull(name)) return default
        return (security.opt(name) as? Number)?.toDouble() ?: Double.NaN
    }
    return number("attempts_left", 1.0) > 0 && number("cooldown", 0.0) == 0.0
}

internal fun validSession(data: JSONObject): String {
    val code = data.opt("session_id") as? String ?: fail(Failure.QR)
    if (code.isBlank() || code.any(Char::isISOControl) || code.toByteArray().size > 2048) fail(Failure.QR)
    return code
}

internal fun isFresh(start: Long, now: Long) = start > 0 && now >= start && now - start < 15_000

internal fun displayName(data: String): String = runCatching {
    val raw = data.split("&").single { it.startsWith("user=") }.drop(5)
    require(raw.length <= 16384)
    val profile = JSONObject(URLDecoder.decode(raw, "UTF-8"))
    listOf("first_name", "last_name").mapNotNull { (profile.opt(it) as? String)?.trim() }
        .filter { it.length in 1..128 && it.none(Char::isISOControl) }.joinToString(" ")
}.getOrDefault("")


// A system credential prompt may briefly cover the Activity around its callback.
internal fun promptReturnAllowed(verifiedAt: Long, now: Long) =
    verifiedAt >= 0 && now >= verifiedAt && now - verifiedAt < 1_500

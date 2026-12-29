package ru.pixdev.labid

import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import org.json.JSONObject
import java.util.UUID

/** A null account denotes a fresh login. Never log the submitted or returned token. */
internal class LoginAttempt(val account: String?, private val submitted: String) {
    suspend fun confirm(
        request: suspend (Int, Fields) -> Map<*, *>,
        save: suspend (LoginAttempt, String) -> Unit
    ) {
        currentCoroutineContext().ensureActive()
        val response = request(19, loginPayload(submitted))
        currentCoroutineContext().ensureActive()
        val accepted = if ("token" in response) response.text("token") else submitted
        save(this, accepted)
        currentCoroutineContext().ensureActive()
    }

    /** Called under the vault lock. A null result means the current record needs no write. */
    fun updated(record: JSONObject, accepted: String): JSONObject? {
        if (account == null) {
            if (record.has("account") || record.has("token")) fail(Failure.DENIED)
        } else {
            if (record.opt("account") != account || record.opt("token") != submitted) fail(Failure.DENIED)
            if (accepted == submitted) return null
        }
        val copy = JSONObject(record.toString())
        if (account == null) copy.put("account", UUID.randomUUID().toString())
        return copy.put("token", accepted)
    }
}

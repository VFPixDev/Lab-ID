package ru.pixdev.labid

import kotlinx.coroutines.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class LoginAttemptTest {
    private val saved = LoginAttempt("account-a", "initial")

    private fun fixture() = JSONObject().put("device", "fixed-device").put("account", "account-a")
        .put("token", "initial").put("box", "wrapped").put("bio", "independent")
        .put("web", JSONObject().put("photo", "fixture"))
        .put("secure", JSONObject().put("key", "fixture"))

    private fun assertRecord(expected: JSONObject, actual: JSONObject) {
        assertEquals(expected.length(), actual.length())
        for (key in expected.keys()) assertEquals(expected.get(key).toString(), actual.get(key).toString())
    }

    @Test fun firstLoginStoresAcceptedTokenOrSubmittedFallback() = runBlocking {
        for (fields in listOf(mapOf("token" to "rotated"), emptyMap())) {
            val before = JSONObject().put("device", "fixed-device")
            var calls = 0
            LoginAttempt(null, "initial").confirm({ op, body ->
                assertEquals(19, op)
                assertEquals("initial", body["token"])
                assertEquals(-1, body["draftsSync"])
                assertEquals(0, body["chatsCount"])
                assertEquals("26.12.10", MAX_VERSION)
                fields
            }) { attempt, accepted ->
                calls++
                val next = requireNotNull(attempt.updated(before, accepted))
                assertEquals(fields["token"] ?: "initial", next.getString("token"))
                assertTrue(next.getString("account").isNotBlank())
                assertEquals("fixed-device", next.getString("device"))
                assertFalse(before.has("token"))
            }
            assertEquals(1, calls)
        }
    }

    @Test fun restoreUpdatesOnlyLoginTokenAndUsesItNextTime() = runBlocking {
        val original = fixture()
        var record = original
        val tokens = mutableListOf<String>()
        for (reply in listOf(mapOf("token" to "rotated"), emptyMap(), mapOf("token" to "rotated"))) {
            val attempt = LoginAttempt(record.getString("account"), record.getString("token"))
            attempt.confirm({ _, body ->
                tokens += body.getValue("token") as String
                reply
            }) { submitted, accepted ->
                val updated = submitted.updated(record, accepted)
                if (tokens.size > 1) assertNull(updated) else record = requireNotNull(updated)
            }
        }
        assertEquals(listOf("initial", "rotated", "rotated"), tokens)
        assertRecord(fixture().put("token", "rotated"), record)
        assertRecord(fixture(), original)
    }

    @Test fun staleRepliesCannotOverwriteNewerLoginOrRecreateLoggedOutAccount() {
        for (record in listOf(fixture().put("account", "account-b"), fixture().put("token", "newer"),
            JSONObject().put("device", "fixed-device"))) {
            val before = record.toString()
            assertEquals(Failure.DENIED, assertThrows(LabError::class.java) {
                saved.updated(record, "stale")
            }.reason)
            assertEquals(before, record.toString())
        }
        assertThrows(LabError::class.java) { LoginAttempt(null, "fresh").updated(fixture(), "stale") }
        Unit
    }

    @Test fun failedLoginNeverSavesEvenWithTokenInResponse() = runBlocking {
        val errors = mapOf("login.token" to Failure.LOGIN_TOKEN, "login.blocked" to Failure.LOGIN_BLOCKED,
            "login.flood" to Failure.LOGIN_FLOOD, "user.not.found" to Failure.LOGIN_UNKNOWN_USER,
            "service.unavailable" to Failure.LOGIN_UNAVAILABLE, "other" to Failure.REJECTED)
        for ((code, expected) in errors) {
            for (packet in listOf(
                Packet(3, 1, 19, mapOf("error" to code, "token" to "ignored")),
                Packet(1, 1, 19, mapOf("error" to mapOf("code" to code), "token" to "ignored")),
                Packet(3, 1, 19, mapOf("code" to code)),
                Packet(1, 1, 19, mapOf("status" to "failed", "code" to code, "token" to "ignored"))
            )) {
                val error = runCatching {
                    saved.confirm({ _, _ -> packet.result() }) { _, _ -> error("unexpected write") }
                }.exceptionOrNull() as LabError
                assertEquals(expected, error.reason)
            }
        }
    }

    @Test fun businessFailureIsRejectedForEveryAuthStep() {
        for (op in listOf(17, 18, 19, 115, 224, 288, 289, 291)) {
            val packet = Packet(1, 1, op, mapOf("status" to "failed", "token" to "ignored"))
            assertEquals(Failure.REJECTED, assertThrows(LabError::class.java) { packet.result() }.reason)
        }
    }

    @Test fun malformedTokenDoesNotReplaceCurrentRecord() = runBlocking {
        for (payload in listOf(null, "bad", mapOf("token" to null), mapOf("token" to "   "),
            mapOf("token" to 123), mapOf("token" to "x".repeat(8193)))) {
            val error = runCatching {
                saved.confirm({ _, _ -> Packet(1, 1, 19, payload).result() }) { _, _ -> error("unexpected write") }
            }.exceptionOrNull() as LabError
            assertEquals(Failure.FORMAT, error.reason)
        }
    }

    @Test fun cancellationDiscardsLateReplyAndPreventsContinuationAfterCommit() = runBlocking {
        var writes = 0
        for (cancelOnReply in listOf(true, false)) {
            launch {
                saved.confirm({ _, _ ->
                    if (cancelOnReply) cancel()
                    mapOf("token" to "rotated")
                }) { _, _ ->
                    writes++
                    cancel()
                }
                error("must not open ID")
            }.join()
            assertEquals(if (cancelOnReply) 0 else 1, writes)
        }
    }

    @Test fun failedSaveStopsBeforeOpeningIdAndLeavesOriginalRecordIntact() = runBlocking {
        val original = fixture()
        val failure = runCatching {
            saved.confirm({ _, _ -> mapOf("token" to "rotated") }) { attempt, accepted ->
                assertNotNull(attempt.updated(original, accepted))
                fail(Failure.SAVE_LOGIN)
            }
            error("must not open ID")
        }.exceptionOrNull() as LabError
        assertEquals(Failure.SAVE_LOGIN, failure.reason)
        assertRecord(fixture(), original)
    }
}

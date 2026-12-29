package ru.pixdev.labid

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.net.URI
import java.util.Base64

class ProtocolTest {
    @Test fun usesSameSyntheticFramesAsIos() {
        val vectors = JSONArray(File("../../ios/tests/protocol-vectors.json").readText())
        assertEquals(37, vectors.length())
        for (i in 0 until vectors.length()) {
            val vector = vectors.getJSONObject(i)
            val bytes = Base64.getDecoder().decode(vector.getString("frame"))
            if (vector.isNull("expected")) {
                assertThrows(Exception::class.java) { Wire.decode(bytes) }
            } else {
                val expected = vector.getJSONObject("expected")
                val packet = Wire.decode(bytes)
                assertEquals(expected.getInt("seq"), packet.seq)
                assertEquals(expected.getInt("opcode"), packet.opcode)
                assertEquals(expected.getInt("cmd"), packet.cmd)
                checkValue(expected.get("payload"), packet.payload)
            }
        }
    }

    private fun checkValue(expected: Any, actual: Any?) {
        when (expected) {
            is JSONObject -> {
                val map = actual as Map<*, *>
                assertEquals(expected.length(), map.size)
                for (key in expected.keys()) checkValue(expected.get(key), map.getValueUntyped(key))
            }
            is JSONArray -> {
                val list = actual as List<*>
                assertEquals(expected.length(), list.size)
                for (i in list.indices) checkValue(expected.get(i), list[i])
            }
            is Number -> assertEquals(expected.toDouble(), (actual as Number).toDouble(), 0.0)
            JSONObject.NULL -> assertNull(actual)
            else -> assertEquals(expected, actual)
        }
    }

    private fun Map<*, *>.getValueUntyped(key: String): Any? {
        assertTrue(containsKey(key))
        return this[key]
    }

    @Test fun outboundFrameUsesFullSequence() {
        val request = Wire.decode(Wire.encode(300, 160, mapOf("botId" to BOT)))
        assertEquals(300, request.seq)
        assertEquals(160, request.opcode)
        assertEquals(BOT.toLong(), (request.payload as Map<*, *>)["botId"])
        assertNull(Wire.decode(Wire.encode(1, 288)).payload)
    }

    @Test fun syntheticLinkPreservesSignedData() {
        val data = "signature=a%2Bb%3D&auth_date=99"
        val launch = Launch.parse(mapOf("url" to "$ORIGIN/#WebAppData=signature%3Da%252Bb%253D%26auth_date%3D99&WebAppPlatform=ios"))
        assertEquals(data, launch.signedData)
        assertTrue(launch.url.contains("WebAppPlatform=android"))
        assertFalse(launch.url.contains("Platform=ios"))
    }

    @Test fun externalOriginsAndDuplicateSignedDataAreRejected() {
        val invalid = listOf("https://digital-id.max.ru.evil.invalid", "https://user@digital-id.max.ru",
            "http://digital-id.max.ru", "https://digital-id.max.ru:444")
        invalid.forEach { assertThrows(Exception::class.java) { Launch.parse(mapOf("url" to "$it/#WebAppData=x")) } }
        assertThrows(Exception::class.java) { Launch.parse(mapOf("url" to "$ORIGIN/#WebAppData=x&WebAppData=y")) }
    }

    @Test fun malformedSignedFieldsCannotStartId() {
        for (bad in listOf("hash=%ZZ", "hash=%", "hash=%a", "missing", "=empty", "hash=ok&status",
            "start_param=ok&start_param=ok", "start_param=one&start%5Fparam=two", "hash=x&".repeat(130) + "hash=x")) {
            val encoded = java.net.URLEncoder.encode(bad, "UTF-8")
            assertThrows(Exception::class.java) { Launch.parse(mapOf("url" to "$ORIGIN/#WebAppData=$encoded")) }
        }
    }

    @Test fun promptMustReturnToForegroundPromptly() {
        assertTrue(promptReturnAllowed(100, 100))
        assertTrue(promptReturnAllowed(100, 1599))
        assertFalse(promptReturnAllowed(100, 1600))
        assertFalse(promptReturnAllowed(100, 99))
        assertFalse(promptReturnAllowed(100, 99999999))
    }

    @Test fun mismatchCanBeInEitherParameter() {
        val bad = Base64.getUrlEncoder().withoutPadding().encodeToString("""{"guError":"ERROR_PHONE_MISMATCH"}""".toByteArray())
        for (test in listOf(
            mapOf("url" to "$ORIGIN/#WebAppData=x", "startParam" to bad),
            mapOf("url" to "$ORIGIN/#WebAppData=start_param%3D$bad"),
            mapOf("url" to "$ORIGIN/#WebAppData=start_param%3DERROR_PHONE_MISMATCH")
        )) assertEquals(Failure.MISMATCH, assertThrows(LabError::class.java) { Launch.parse(test) }.reason)
    }

    @Test fun apiOnlyAcceptsKnownPathsAndHosts() {
        val url = "https://ext-api.max.ru/v3.1/digital-id"
        assertTrue(allowedRequest(URI("$url/authorization"), "POST"))
        assertTrue(allowedRequest(URI("$url/security-status"), "GET"))
        assertFalse(allowedRequest(URI("$url/delete-profile"), "DELETE"))
        listOf("$url/delete-profile", "$url/../token", "$url/%2e%2e/token", "$url/authorization#redirect",
            "https://ext-api.max.ru.evil.invalid/v3.1/digital-id/authorization",
            "https://user@ext-api.max.ru/v3.1/digital-id/authorization",
            "https://ext-api.max.ru/other").forEach { assertFalse(allowedRequest(URI(it), "POST")) }
    }

    @Test fun challengeUsesRealDeadlineAndPoll() {
        val fields = mapOf("qrLink" to "https://max.ru/:auth/synthetic", "trackId" to "test", "ttl" to 60000,
            "pollingInterval" to 4000)
        val challenge = Challenge.parse(fields, 77)
        assertEquals(4000L, challenge.interval)
        challenge.check(60076)
        assertEquals(Failure.EXPIRED, assertThrows(LabError::class.java) { challenge.check(60077) }.reason)
        assertFalse(Challenge.confirmed(mapOf("status" to mapOf("loginAvailable" to "true"))))
        assertTrue(Challenge.confirmed(mapOf("status" to mapOf("loginAvailable" to true))))
        assertThrows(Exception::class.java) { Challenge.parse(fields + ("qrLink" to "https://max.ru/user"), 0) }
    }

    @Test fun strictQrStatusAndFreshness() {
        val direct = JSONObject().put("status", 200).put("body", """{"status":"success","data":{"session_id":"fixture"}}""")
        assertEquals("fixture", validSession(idData(direct)))
        val failed = JSONObject().put("status", 200).put("body", """{"status":"failed","data":{"session_id":"fixture"}}""")
        assertThrows(LabError::class.java) { idData(failed) }
        assertThrows(LabError::class.java) { idData(direct.put("status", 401)) }
        for (value in listOf("", " ", "line\nbreak", "a".repeat(2049), false))
            assertThrows(LabError::class.java) { validSession(JSONObject().put("session_id", value)) }
        assertTrue(isFresh(25, 15024))
        assertFalse(isFresh(25, 15025))
        assertFalse(isFresh(25, 24))
    }

    @Test fun requiresLocalStampAndServerBinding() {
        val profile = JSONObject("""{"timestamp":111,"device_id":"test"}""")
        assertTrue(isBound(profile, "test", 111))
        assertFalse(isBound(profile, "test", null))
        assertFalse(isBound(profile, "test", "111"))
        assertFalse(isBound(profile, "other", 111))
        assertFalse(isBound(profile.put("attempts_left", 0), "test", 111))
        assertFalse(isBound(profile.put("attempts_left", 1).put("cooldown", 10), "test", 111))
        val data = """{"data":"a","timestamp":50,"ttl":100}"""
        assertEquals("a", storedValue(data, 140))
        assertNull(storedValue(data, 151))
        assertNull(storedValue(data, 1))
    }

    @Test fun phoneInputAndRevocation() {
        assertEquals("+70000000000", normalizePhone("8 (000) 000-00-00"))
        assertEquals("+70000000000", normalizePhone("0000000000"))
        assertNull(normalizePhone("000"))
        assertNull(normalizePhone("+79999999999abc"))
        assertEquals(Failure.REVOKED, refusal(mapOf("error" to "auth.session-revoked")))
        assertEquals(Failure.REJECTED, refusal(mapOf("error" to "UNKNOWN")))
    }
}

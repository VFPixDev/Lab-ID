package ru.pixdev.labid

import kotlinx.coroutines.*
import org.junit.Assert.*
import org.junit.Test

class PhoneAuthTest {
    private val phone = "+70000000000"
    private val address = "https://id.vk.ru/not_robot_captcha?sid=synthetic"
    private val reply = mapOf("token" to "fixture-otp", "codeLength" to 5, "altActionDuration" to 22001)
    private val message = """{"action":"result","token":"fixture-vk"}"""

    @Test fun ordinaryLoginDoesNotStartWebView() = runBlocking {
        var count = 0
        val code = requestPhoneCode(phone, false, { 20L }, { op, args ->
            assertEquals(17, op)
            assertEquals(mapOf("phone" to phone, "language" to "ru", "type" to "START_AUTH"), args)
            count++
            reply
        }) { error("unexpected verifier") }
        assertEquals(1, count)
        assertEquals(5, code.length)
        assertEquals(23_020L, code.retryAt)
        assertEquals(600_020L, code.expires)
    }

    @Test fun onlyCaptchaTriggersCheckAndTokenRetry() = runBlocking {
        for (resend in listOf(false, true)) {
            val ops = mutableListOf<Int>()
            var initial: Fields? = null
            val code = requestPhoneCode(phone, resend, { 4L }, { op, args ->
                ops.add(op)
                when (ops.size) {
                    1 -> {
                        initial = args
                        assertEquals(if (resend) "RESEND" else "START_AUTH", args["type"])
                        fail(refusal(mapOf("error" to mapOf("code" to "captcha.validation-failed"))))
                    }
                    2 -> {
                        assertEquals(mapOf("source" to "auth", "identifier" to phone), args)
                        mapOf("link" to address)
                    }
                    else -> {
                        assertEquals(requireNotNull(initial) + ("captchaToken" to "fixture-vk"), args)
                        reply
                    }
                }
            }) { url ->
                assertEquals(address, url)
                captchaResult(message, CAPTCHA_ORIGIN, true, url, address)
            }
            assertEquals("fixture-otp", code.token)
            assertEquals(listOf(17, 224, 17), ops)
        }
    }

    @Test fun repeatedRefusalCannotCreateALoop() {
        for (issue in listOf(Failure.CAPTCHA, Failure.REJECTED, Failure.CONNECTION)) {
            val ops = mutableListOf<Int>()
            val error = assertThrows(LabError::class.java) {
                runBlocking {
                    requestPhoneCode(phone, false, { 7L }, { op, _ ->
                        ops.add(op)
                        if (op == 224) mapOf("link" to address) else fail(issue)
                    }) { "fixture" }
                }
            }
            assertEquals(issue, error.reason)
            assertEquals(if (issue == Failure.CAPTCHA) listOf(17, 224, 17) else listOf(17), ops)
        }
    }

    @Test fun closedExpiredOrMalformedResultNeverSendsCode() {
        for (action in listOf("close", "expired", "missing", "empty", "large", "elapsed", "clock", "slow-link")) {
            val ops = mutableListOf<Int>()
            var now = 100L
            val error = assertThrows(LabError::class.java) {
                runBlocking {
                    requestPhoneCode(phone, false, { now }, { op, _ ->
                        ops.add(op)
                        if (op == 17) fail(Failure.CAPTCHA)
                        if (action == "slow-link") now += 300_000
                        mapOf("link" to address)
                    }) {
                        when (action) {
                            "slow-link" -> error("stale link")
                            "empty" -> ""
                            "large" -> "x".repeat(16_385)
                            "elapsed" -> { now += 300_000; "fixture" }
                            "clock" -> { now--; "fixture" }
                            else -> captchaResult("""{"action":"$action"}""", CAPTCHA_ORIGIN, true, address, address)
                        }
                    }
                }
            }
            assertEquals(listOf(17, 224), ops)
            assertEquals(when (action) {
                "close" -> Failure.CAPTCHA_CANCEL
                "expired", "elapsed", "clock", "slow-link" -> Failure.EXPIRED
                else -> Failure.CAPTCHA
            }, error.reason)
        }
    }

    @Test fun staleResultAfterCancellationIsDiscarded() = runBlocking {
        val ops = mutableListOf<Int>()
        val pending = CompletableDeferred<String>()
        val task = launch(start = CoroutineStart.UNDISPATCHED) {
            requestPhoneCode(phone, false, { 2L }, { op, _ ->
                ops.add(op)
                if (op == 17) fail(Failure.CAPTCHA)
                mapOf("link" to address)
            }) { pending.await() }
        }
        task.cancel()
        pending.complete("stale")
        task.join()
        assertTrue(task.isCancelled)
        assertEquals(listOf(17, 224), ops)
    }

    @Test fun strictDestinationAndFrame() {
        for (url in listOf(address.replace("https:", "http:"), address.replace("id.vk.ru", "id.vk.ru.example.test"),
            address.replace("id.vk.ru", "u@id.vk.ru"), address.replace("id.vk.ru", "id.vk.ru:443"),
            address.replace("not_robot", "%6Eot_robot"), "$address#fragment", "$CAPTCHA_ORIGIN$CAPTCHA_PATH",
            "$CAPTCHA_ORIGIN/other?sid=x", "$CAPTCHA_ORIGIN/b/../not_robot_captcha?sid=x")) {
            assertFalse(captchaUrl(url))
        }
        assertThrows(LabError::class.java) { captchaResult(message, CAPTCHA_ORIGIN, false, address, address) }
        assertThrows(LabError::class.java) { captchaResult(message, ORIGIN, true, address, address) }
        assertThrows(LabError::class.java) { captchaResult(message, CAPTCHA_ORIGIN, true, address + "x", address) }
        for (raw in listOf("bad", """{"action":"result","token":true}""", """{"action":"result","token":" " }"""))
            assertThrows(LabError::class.java) { captchaResult(raw, CAPTCHA_ORIGIN, true, address, address) }
    }

    @Test fun strictCodeLengthAndCooldown() {
        for (length in listOf(2, 9, 5.1, "5", true, Double.NaN))
            assertThrows(LabError::class.java) { CodeChallenge.parse(reply + ("codeLength" to length), 0) }
        assertEquals(6, CodeChallenge.parse(mapOf("token" to "otp"), 0).length)
        assertEquals(600_000L, CodeChallenge.parse(reply + ("altActionDuration" to 800_000), 0).retryAt)
        assertEquals(1000L, CodeChallenge.parse(reply + ("altActionDuration" to 1), 0).retryAt)
    }
}

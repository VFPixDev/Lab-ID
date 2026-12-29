package ru.pixdev.labid

import android.os.SystemClock
import android.text.InputType
import android.view.Gravity
import android.widget.ImageView
import kotlinx.coroutines.*

internal suspend fun MaxSession.connect(device: String, ui: Screens) {
    val metrics = ui.root.resources.displayMetrics
    open(device, "Android ${android.os.Build.VERSION.RELEASE}",
        "${metrics.heightPixels}x${metrics.widthPixels} ${metrics.density}x")
}

internal class Login(
    private val ui: Screens, private val vault: Vault, private val log: Audit,
    private val done: () -> Unit
) {
    private var scope = MainScope()
    private var session: MaxSession? = null
    private var busy = false
    private var saving = false
    private var phoneNumber = ""
    private var cooldown = 0L
    private var resendCountdown: Job? = null
    private var checkingCaptcha = false
    private var validUntil = 0L
    private var otpLength = 6
    private var step = Step.PHONE
    private var codeImage: ImageView? = null
    private var qrDeadline = 0L
    private enum class Step { PHONE, OTP, PASSWORD, QR }

    fun close() {
        saving = false
        checkingCaptcha = false
        resendCountdown = null
        scope.cancel()
        session?.close()
        session = null
        codeImage?.setImageDrawable(null)
        codeImage = null
        busy = false
    }

    fun reset(error: String? = null) {
        close()
        scope = MainScope()
        form(Step.PHONE, error = error)
    }

    fun pause() {
        // A web result delivered behind another app must never initiate an SMS.
        if (checkingCaptcha) reset(Failure.CAPTCHA_CANCEL.description)
    }

    fun resume() {
        if (codeImage != null && SystemClock.elapsedRealtime() >= qrDeadline) reset(Failure.EXPIRED.description)
    }

    fun back(): Boolean {
        if (saving) return true
        if (step == Step.PHONE && !busy) return false
        reset()
        return true
    }

    private fun runStep(task: suspend () -> Unit) {
        if (busy) return
        busy = true
        resendCountdown?.cancel()
        val attempt = scope
        attempt.launch {
            try { task() }
            catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                if (attempt !== scope || !isActive) return@launch
                val issue = (e as? LabError)?.reason ?: Failure.FORMAT
                log.event(Audit.Event.ERROR, issue.ordinal)
                reset(issue.description)
            } finally { if (scope === attempt) busy = false }
        }
    }

    private suspend fun connect(): MaxSession {
        val socket = MaxSession(log)
        session = socket
        socket.connect(vault.device, ui)
        return socket
    }

    private fun requestCode(number: String, resend: Boolean) = runStep {
        phoneNumber = number
        ui.progress("Запрашиваем код в MAX…")
        val socket = if (resend) requireNotNull(session) else connect()
        val code = requestPhoneCode(number, resend, SystemClock::elapsedRealtime, request = { operation, fields ->
            currentCoroutineContext().ensureActive()
            if (session !== socket || ui.concealed) fail(Failure.CAPTCHA_CANCEL)
            if (operation == 224) {
                // MAX rejected the previous attempt without issuing an OTP.
                checkingCaptcha = true
                cooldown = 0
            } else {
                checkingCaptcha = false
                cooldown = SystemClock.elapsedRealtime() + 60_000
            }
            socket.request(operation, fields)
        }, verify = { url ->
            val start = SystemClock.elapsedRealtime()
            log.event(Audit.Event.CAPTCHA_OPEN)
            val token = try { CaptchaPage(ui, url).show() }
            finally { log.event(Audit.Event.CAPTCHA_RETURN, began = start) }
            ui.progress("Запрашиваем код в MAX…")
            token
        })
        otpLength = code.length
        cooldown = code.retryAt
        validUntil = code.expires
        form(Step.OTP, code.token)
    }

    private fun form(stage: Step, challenge: String = "", error: String? = null): Unit = with(ui) {
        step = stage
        codeImage?.setImageDrawable(null)
        codeImage = null
        val phone = stage == Step.PHONE
        val password = stage == Step.PASSWORD
        val status = text(error.orEmpty(), 15, android.graphics.Color.rgb(255, 136, 129))
        body().apply {
            space(20)
            addView(line().apply {
                addView(icon(R.drawable.logo).apply { clearColorFilter() }, dp(30), dp(30))
                addView(text(" Lab ID", 24, medium = true))
            })
            space(36)
            header(when (stage) {
                Step.PHONE -> "Вход в MAX"
                Step.OTP -> "Код подтверждения"
                else -> "Пароль MAX"
            })
            addView(text(when (stage) {
                Step.PHONE -> "Введите номер телефона, к которому привязан ваш аккаунт MAX."
                Step.OTP -> resources.getString(R.string.otp_hint, otpLength)
                else -> "Для двухэтапной проверки введите пароль аккаунта MAX."
            }, 17, subtle))
            space(26)
            val submit = button(if (phone) "Получить код" else "Продолжить") {}
            val field = input(
                if (phone) "+7 (000) 000-00-00" else if (password) "Пароль" else "Код подтверждения",
                if (phone) InputType.TYPE_CLASS_PHONE else if (password)
                    InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD else InputType.TYPE_CLASS_NUMBER,
                if (phone) 24 else if (password) 512 else otpLength
            ) { submit.performClick() }
            if (phone && phoneNumber.isNotEmpty()) {
                field.setText(phoneNumber)
                field.setSelection(phoneNumber.length)
            }
            addView(field, MATCH, WRAP)
            space(16)
            addView(submit, MATCH, WRAP)
            if (stage == Step.OTP) {
                val resend = button("Запросить снова", false) {
                    val now = SystemClock.elapsedRealtime()
                    if (now >= validUntil) reset(Failure.EXPIRED.description)
                    else if (now >= cooldown) requestCode(phoneNumber, true)
                }
                space(12)
                addView(resend, MATCH, WRAP)
                resendCountdown = scope.launch {
                    while (isActive) {
                        val left = cooldown - SystemClock.elapsedRealtime()
                        if (left <= 0L) break
                        resend.isEnabled = false
                        resend.text = resources.getString(R.string.cooldown, (left + 999) / 1000)
                        delay(minOf(left, 1000L))
                    }
                    resend.isEnabled = true
                    resend.setText(R.string.resend)
                }
            }
            space(12)
            addView(button(if (phone) "Войти по QR-коду" else "Другой способ входа", false) {
                if (phone) startQr() else reset()
            }.apply {
                if (phone) {
                    setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ic_qr, 0, 0, 0)
                    compoundDrawableTintList = android.content.res.ColorStateList.valueOf(mint)
                }
            }, MATCH, WRAP)
            space(16)
            addView(status)
            space(32)
            addView(line().apply {
                gravity = Gravity.CENTER
                addView(icon(R.drawable.ic_lock), dp(18), dp(18))
                addView(text("  Вход сохранится на этом устройстве", 14, subtle))
            })
            submit.setOnClickListener {
                if (busy) return@setOnClickListener
                val raw = field.text.toString()
                val now = SystemClock.elapsedRealtime()
                if (phone) {
                    val number = normalizePhone(raw)
                    if (number == null) { status.text = "Введите полный номер телефона."; return@setOnClickListener }
                    if (now < cooldown) {
                        status.text = resources.getString(R.string.cooldown, (cooldown - now + 999) / 1000)
                        return@setOnClickListener
                    }
                    requestCode(number, false)
                } else {
                    if (now >= validUntil) { reset(Failure.EXPIRED.description); return@setOnClickListener }
                    if (raw.isEmpty() || (!password && (raw.length != otpLength || raw.any { it !in '0'..'9' }))) {
                        status.text = if (password) "Введите пароль." else "Код должен содержать $otpLength цифр."
                        return@setOnClickListener
                    }
                    field.text.clear()
                    runStep {
                        progress("Подтверждаем вход…")
                        val socket = requireNotNull(session)
                        val response = try {
                            if (password) socket.request(115, mapOf("trackId" to challenge, "password" to raw))
                            else socket.request(18, mapOf("token" to challenge, "verifyCode" to raw, "authTokenType" to "CHECK_CODE"))
                        } catch (e: LabError) {
                            if (e.reason !in listOf(Failure.PASSWORD, Failure.CODE, Failure.REJECTED)) throw e
                            form(stage, challenge, e.reason.description)
                            return@runStep
                        }
                        accept(response)
                    }
                }
            }
        }
        Unit
    }

    private suspend fun accept(result: Map<*, *>) {
        val login = result.value("tokenAttrs").value("LOGIN")
        if (login["token"] == null) {
            val track = result.value("passwordChallenge").text("trackId", 2048)
            validUntil = SystemClock.elapsedRealtime() + 600_000
            form(Step.PASSWORD, track)
            return
        }
        val socket = requireNotNull(session)
        LoginAttempt(null, login.text("token")).confirm(socket::request) { attempt, accepted ->
            if (session !== socket) throw CancellationException()
            saving = true
            vault.saveLogin(attempt, accepted)
        }
        done()
    }

    private fun startQr() = runStep {
        step = Step.QR
        ui.progress("Запрашиваем QR для входа…")
        val socket = connect()
        val began = SystemClock.elapsedRealtime()
        val challenge = Challenge.parse(socket.request(288), began)
        val image = qrBitmap(challenge.url)
        qrDeadline = challenge.deadline
        challenge.check(SystemClock.elapsedRealtime())
        with(ui) {
            body().apply {
                header("Вход по QR-коду")
                codeImage = code().apply {
                    contentDescription = "QR-код для входа в аккаунт MAX"
                    setImageBitmap(image)
                }
                space(20)
                addView(text("Отсканируйте код в MAX на другом устройстве и подтвердите вход.", 16, subtle))
                space(18)
                addView(button("Войти по телефону", false) { reset() }, MATCH, WRAP)
            }
        }
        val track = mapOf("trackId" to challenge.track)
        val confirmed = withTimeoutOrNull(challenge.deadline - SystemClock.elapsedRealtime()) {
            while (true) {
                delay(challenge.interval)
                challenge.check(SystemClock.elapsedRealtime())
                if (Challenge.confirmed(socket.request(289, track))) break
            }
            true
        }
        if (confirmed != true) fail(Failure.EXPIRED)
        challenge.check(SystemClock.elapsedRealtime())
        codeImage?.setImageDrawable(null)
        codeImage = null
        ui.progress("Подтверждаем вход…")
        accept(socket.request(291, track))
    }
}

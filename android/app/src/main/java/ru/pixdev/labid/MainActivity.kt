package ru.pixdev.labid

import androidx.activity.ComponentActivity
import androidx.core.content.edit
import androidx.core.graphics.drawable.toDrawable
import androidx.activity.OnBackPressedCallback
import android.app.AlertDialog
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.*
import android.graphics.drawable.*
import android.os.Bundle
import android.os.SystemClock
import android.view.*
import android.widget.*
import kotlinx.coroutines.*

class MainActivity : ComponentActivity() {
    private val ui by lazy { Screens(this) }
    private val log = Audit()
    private val vault by lazy { Vault(this, log) }
    private val prefs by lazy { getSharedPreferences("appearance", MODE_PRIVATE) }
    private val scope = MainScope()
    private var operation: Job? = null
    private var login: Login? = null
    private var session: MaxSession? = null
    private var unlock: Unlock? = null
    private var official: OfficialPage? = null
    private var active = false
    private var loaded = false
    private var openOnResume = false
    private var settings = false
    private var authenticated = false
    private var qrIssued = 0L
    private var dialog: AlertDialog? = null
    private var signingOut = false
    private val useCard get() = prefs.getBoolean("native", true)
    private val boost get() = prefs.getBoolean("brightness", true)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        androidx.core.view.WindowCompat.setDecorFitsSystemWindows(window, false)
        setContentView(ui.root)
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = back()
        })
        load()
    }

    private fun load() {
        ui.progress("Открываем Lab ID…")
        scope.launch {
            try {
                vault.load()
                loaded = true
                route()
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { showError(Failure.STORE) }
        }
    }

    private fun route() {
        if (vault.account == null) {
            login = Login(ui, vault, log) {
                login?.close()
                login = null
                route()
            }.also { it.reset() }
        } else if (active) openId() else openOnResume = true
    }

    private fun cancelScreen() {
        operation?.cancel()
        operation = null
        dialog?.dismiss()
        dialog = null
        official?.close()
        official = null
        session?.close()
        session = null
        unlock?.clear()
        unlock = null
        qrIssued = 0
        brightness(false)
        ui.nav()
        settings = false
        authenticated = false
    }

    private fun openId(web: Boolean = !useCard, destination: String? = null, usePin: Boolean = false) {
        if (!active) { openOnResume = true; return }
        val account = vault.account ?: return
        cancelScreen()
        openOnResume = false
        ui.progress("Открываем Цифровой ID…")
        operation = scope.launch {
            try {
                val guard = Unlock(this@MainActivity, vault, account)
                unlock = guard
                guard.enter(this, usePin)
                // Never start a signed request while backgrounded after a credential activity.
                val verifiedAt = SystemClock.elapsedRealtime()
                while (!active && promptReturnAllowed(verifiedAt, SystemClock.elapsedRealtime())) delay(32)
                ensureActive()
                if (!active || !promptReturnAllowed(verifiedAt, SystemClock.elapsedRealtime())) {
                    guard.clear()
                    if (!active) {
                        cancelScreen()
                        openOnResume = true
                        return@launch
                    }
                    fail(Failure.LOCKED)
                }
                authenticated = true
                val native = !web && guard.canUseCard && vault.stamp() != null
                val token = if (native) guard.takeToken(this) else null
                val socket = MaxSession(log)
                session = socket
                socket.connect(vault.device, ui)
                vault.savedLogin(account).confirm(socket::request) { attempt, accepted ->
                    if (session !== socket) throw CancellationException()
                    vault.saveLogin(attempt, accepted)
                }
                val launch = Launch.parse(socket.request(160, mapOf("botId" to BOT)))
                ensureActive()
                ui.nav(false) { showSettings() }
                if (token != null) {
                    nativeId(launch, token)
                } else {
                    val page = OfficialPage(this@MainActivity, this, vault, guard, socket, launch, log,
                        { Toast.makeText(this@MainActivity, it, Toast.LENGTH_LONG).show() },
                        { reason -> if (reason == null) showSettings() else showError(reason) })
                    official = page
                    ui.show(page.open(destination))
                }
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                ensureActive()
                showError((e as? LabError)?.reason ?: if (authenticated) Failure.PAGE else Failure.LOCKED)
            }
        }
    }

    private suspend fun nativeId(launch: Launch, token: String) = coroutineScope {
        var image: ImageView? = null
        val photo = async { photoBitmap(vault) }
        DigitalId(launch, log).display(vault, token) { bitmap, began ->
            if (bitmap == null) {
                image?.setImageDrawable(null)
                image = null
                ui.progress("Обновляем QR-код…")
                brightness(false)
                qrIssued = 0
            } else {
                if (image == null) {
                    val (view, avatar) = card(displayName(launch.signedData))
                    image = view
                    launch {
                        photo.await()?.let {
                            avatar.clearColorFilter()
                            avatar.setPadding(0, 0, 0, 0)
                            avatar.scaleType = ImageView.ScaleType.CENTER_CROP
                            avatar.setImageBitmap(it)
                        }
                    }
                }
                qrIssued = began
                image?.setImageDrawable(bitmap.toDrawable(resources).apply { isFilterBitmap = false })
                brightness(active && boost)
            }
        }
    }

    private fun card(name: String): Pair<ImageView, ImageView> = with(ui) {
        val outer = body(centerVertically = true)
        val content = column().apply {
            setPadding(dp(18), dp(18), dp(18), dp(14))
            background = GradientDrawable(GradientDrawable.Orientation.TR_BL, intArrayOf(
                Color.rgb(56, 106, 90), Color.rgb(21, 62, 54), Color.rgb(16, 27, 24)
            )).apply {
                cornerRadius = dp(26).toFloat()
                setStroke(dp(1), Color.argb(51, 164, 255, 220))
            }
        }
        outer.addView(content, MATCH, WRAP)
        val avatar = icon(R.drawable.ic_person, mint).apply {
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(Color.rgb(23, 42, 37)) }
            setPadding(dp(12), dp(12), dp(12), dp(12))
            clipToOutline = true
        }
        content.addView(line().apply {
            addView(avatar, dp(64), dp(64))
            addView(column().apply {
                setPadding(dp(14), 0, 0, 0)

                if (name.isNotBlank()) addView(text(name, 20, medium = true).apply { maxLines = 2 })
                addView(text("Цифровой ID", if (name.isBlank()) 20 else 15, Color.rgb(187, 209, 201))
                    .apply { isAccessibilityHeading = true })
            })
        })
        content.space(16)
        val image = content.code().apply { contentDescription = "QR-код Цифрового ID" }
        content.space(16)
        content.addView(line().apply {
            gravity = Gravity.CENTER
            addView(icon(R.drawable.ic_refresh, mint), dp(17), dp(17))
            addView(text("  Автообновление QR", 14, Color.rgb(208, 223, 218)))
        })
        outer.space(26)
        val actions = listOf(
            Triple("Паспорт", R.drawable.ic_card, "passport"),
            Triple("СНИЛС", R.drawable.ic_shield, "snils"),
            Triple("ОМС", R.drawable.ic_cross, "oms"),
            Triple("Все", R.drawable.ic_next, "documents")
        )
        val labels = actions.map { (title, _, _) -> text(title, 13).apply { gravity = Gravity.CENTER } }
        // Keep each caption under its icon, even when large text needs a second row.
        val cellWidth = maxOf(dp(52), labels.maxOf { it.paint.measureText(it.text.toString()).toInt() }) + dp(8)
        val grid = object : GridLayout(this@MainActivity) {
            override fun onMeasure(widthSpec: Int, heightSpec: Int) {
                val columns = if (MeasureSpec.getSize(widthSpec) >= cellWidth * actions.size) actions.size else 2
                if (columnCount != columns) columnCount = columns
                super.onMeasure(widthSpec, heightSpec)
            }
        }
        actions.forEachIndexed { index, (_, res, key) ->
            grid.addView(column().apply {
                gravity = Gravity.CENTER_HORIZONTAL
                isFocusable = true
                addView(icon(res, mint).apply {
                    background = RippleDrawable(ColorStateList.valueOf(0x33FFFFFF), GradientDrawable().apply {
                        shape = GradientDrawable.OVAL
                        setColor(Color.rgb(22, 28, 26))
                    }, null)
                    setPadding(dp(13), dp(13), dp(13), dp(13))
                    isDuplicateParentStateEnabled = true
                }, dp(52), dp(52))
                space(7)
                addView(labels[index], MATCH, WRAP)
                space(8)
                setOnClickListener { openId(web = true, destination = key) }
            }, GridLayout.LayoutParams().apply {
                width = 0
                height = WRAP
                columnSpec = GridLayout.spec(GridLayout.UNDEFINED, GridLayout.FILL, 1f)
            })
        }
        outer.addView(grid, MATCH, WRAP)
        image to avatar
    }

    private fun showError(issue: Failure) = with(ui) {
        log.event(Audit.Event.ERROR, issue.ordinal)
        val canLogout = authenticated
        cancelScreen()
        body().apply {
            header(if (loaded) "Цифровой ID" else "Lab ID")
            addView(text(issue.description, 17, subtle))
            space(24)
            addView(button("Повторить") { if (loaded) openId() else load() }, MATCH, WRAP)
            if (loaded && issue != Failure.SCREEN_LOCK) {
                space(12)
                addView(button("Оригинальная страница MAX", false) { openId(web = true, usePin = issue == Failure.LOCKED) }, MATCH, WRAP)
            }
            if (canLogout) {
                space(12)
                addView(button("Выйти на этом устройстве", false) { confirmLogout() }, MATCH, WRAP)
            }
        }
        Unit
    }

    private fun showSettings() {
        if (!authenticated || signingOut) return
        cancelScreen()
        authenticated = true
        settings = true
        with(ui) {
            nav(true) { if (!it) openId() }
            body().apply {
                header("Настройки")
                section("Приложение")
                row(R.drawable.ic_card, "Вид ID", if (useCard) "Lab ID" else "MAX", bottom = false) {
                    dialog = AlertDialog.Builder(this@MainActivity).setTitle("Вид ID")
                        .setItems(arrayOf("Lab ID · быстрый QR", "Оригинальный MAX")) { _, which ->
                            prefs.edit { putBoolean("native", which == 0) }
                            showSettings()
                        }.show()
                }
                row(R.drawable.ic_sun, "Яркость QR", if (boost) "Авто" else "Системная", top = false) {
                    prefs.edit { putBoolean("brightness", !boost) }
                    showSettings()
                }
                section("Защита")
                row(R.drawable.ic_lock, "Биометрия", if (vault.hasBiometry) "Настроена" else "Настроить") {
                    openId(web = true)
                }
                space(12)
                addView(text("Lab ID блокируется при сворачивании. Быстрый QR доступен после настройки биометрии в оригинальном ID.", 14, subtle))
                section("Поддержка")
                row(R.drawable.ic_share, "Поделиться отчётом") {
                    val share = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, log.report())
                    startActivity(Intent.createChooser(share, "Поделиться отчётом"))
                }
                space(20)
                row(R.drawable.ic_exit, "Выйти из аккаунта", danger = true) { confirmLogout() }
            }
        }
    }

    private fun confirmLogout() {
        if (signingOut) return
        val account = vault.account ?: return
        dialog = AlertDialog.Builder(this).setTitle("Выйти на этом устройстве?")
            .setMessage("Lab ID удалит локальный вход, фото и защиту Цифрового ID. Профиль MAX сохранится.")
            .setNegativeButton("Отмена", null)
            .setPositiveButton("Выйти") { _, _ ->
                signingOut = true
                cancelScreen()
                ui.progress("Завершаем вход…")
                scope.launch {
                    try {
                        vault.logout(account)
                        prefs.edit { clear() }
                        route()
                    } catch (e: CancellationException) { throw e }
                    catch (_: Exception) { showError(Failure.STORE) }
                    finally { signingOut = false }
                }
            }.show()
    }

    private fun brightness(on: Boolean) {
        val level = if (on) 1f else WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        if (window.attributes.screenBrightness != level) {
            window.attributes = window.attributes.apply { screenBrightness = level }
        }
    }

    private fun back() {
        when {
            signingOut -> return
            settings -> openId()
            official != null -> official?.back()
            login?.back() == true -> return
            else -> finish()
        }
    }

    override fun onResume() {
        super.onResume()
        active = true
        login?.resume()
        if (openOnResume || (qrIssued > 0 && !isFresh(qrIssued, SystemClock.elapsedRealtime()))) openId()
        if (qrIssued > 0) brightness(boost)
        ui.concealed = false
    }

    override fun onPause() {
        login?.pause()
        ui.concealed = true
        active = false
        brightness(false)
        super.onPause()
    }

    override fun onStop() {
        super.onStop()
        if (vault.account != null && !signingOut && unlock?.entering != true) {
            log.event(Audit.Event.LOCK)
            cancelScreen()
            ui.progress("Открываем Цифровой ID…")
            openOnResume = true
        }
    }

    override fun onDestroy() {
        login?.close()
        cancelScreen()
        scope.cancel()
        super.onDestroy()
    }
}

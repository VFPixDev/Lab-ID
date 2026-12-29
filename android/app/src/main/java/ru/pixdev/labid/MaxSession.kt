package ru.pixdev.labid

import android.os.SystemClock
import android.util.Log
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import okhttp3.*
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import okio.ByteString
import okio.ByteString.Companion.toByteString
import org.json.JSONObject
import java.net.URI
import java.util.UUID
import java.util.concurrent.TimeUnit

/** Only fixed event names and numbers are logged. Never attach upstream exceptions or URLs. */
internal class Audit {
    private val id = UUID.randomUUID().toString().take(8)
    private val entries = ArrayDeque<String>()
    fun report() = synchronized(entries) { entries.joinToString("\n") }
    enum class Event { OPEN, REQUEST, RESPONSE, REFUSAL, CLOSE, API, API_ERROR, LOCK, SAVE, LOGOUT, WEB, ERROR, CAPTCHA_OPEN, CAPTCHA_RETURN }
    fun event(name: Event, code: Int = 0, began: Long = 0) {
        val duration = if (began == 0L) 0L else SystemClock.elapsedRealtime() - began
        val entry = "$id $name code=$code elapsedMs=$duration"
        synchronized(entries) { if (entries.size >= 100) entries.removeFirst(); entries.addLast(entry) }
        Log.i("LabID", entry)
    }
}

internal val network = OkHttpClient.Builder()
    .followRedirects(false).followSslRedirects(false)
    .retryOnConnectionFailure(false).pingInterval(20, TimeUnit.SECONDS)
    .callTimeout(25, TimeUnit.SECONDS).build()

/** One transport per login attempt. Never re-send a QR track, OTP or password on a new socket. */
internal class MaxSession(private val log: Audit) : WebSocketListener() {
    private val replies = Channel<Packet>(8)
    private val serial = Mutex()
    private var sequence = 0
    private var socket: WebSocket? = null
    private var ready = false

    suspend fun open(device: String, os: String, screen: String, token: String?) {
        check(socket == null)
        log.event(Audit.Event.OPEN)
        socket = network.newWebSocket(
            Request.Builder().url("wss://api.oneme.ru/websocket").header("Origin", "https://web.max.ru").build(), this
        )
        request(6, mapOf("deviceId" to device, "userAgent" to mapOf(
            "deviceType" to "WEB", "pushDeviceType" to "WEBPUSH",
            "deviceName" to "Lab ID", "locale" to "ru", "deviceLocale" to "ru",
            "osVersion" to os, "headerUserAgent" to "Lab ID", "appVersion" to MAX_VERSION,
            "screen" to screen, "timezone" to java.util.TimeZone.getDefault().id, "isPwa" to true
        )))
        if (token != null) request(19, loginPayload(token))
        ready = true
    }

    override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
        try {
            require(bytes.size in 10..Wire.LIMIT + 10)
            val packet = Wire.decode(bytes.toByteArray())
            if (packet.cmd == 0) {
                if (packet.opcode == 1) check(webSocket.send(Wire.encode(packet.seq, 1, cmd = 1).toByteString()))
            } else check(replies.trySend(packet).isSuccess)
        } catch (_: Exception) {
            replies.close(LabError(Failure.FORMAT))
            webSocket.cancel()
        }
    }

    override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
        replies.close(LabError(Failure.CONNECTION))
        webSocket.close(1000, null)
    }

    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
        replies.close(LabError(Failure.CONNECTION))
    }

    fun close() {
        log.event(Audit.Event.CLOSE)
        replies.close(LabError(Failure.CONNECTION))
        socket?.cancel()
    }

    suspend fun request(op: Int, body: Fields? = null): Map<*, *> = serial.withLock {
        check(ready || op == 6 || op == 19)
        val began = SystemClock.elapsedRealtime()
        val seq = ++sequence
        require(seq <= 32767)
        log.event(Audit.Event.REQUEST, op)
        try {
            if (socket?.send(Wire.encode(seq, op, body).toByteString()) != true) fail(Failure.CONNECTION)
            val response = withTimeoutOrNull(25000) { replies.receive() } ?: fail(Failure.CONNECTION)
            require(response.seq == seq && response.opcode == op)
            val result = response.payload as? Map<*, *> ?: emptyMap<Any, Any>()
            if (response.cmd != 1 || result["error"] != null) fail(refusal(result))
            log.event(Audit.Event.RESPONSE, op, began)
            result
        } catch (e: Exception) {
            log.event(Audit.Event.REFUSAL, op, began)
            if (e !is LabError || e.reason == Failure.CONNECTION) close()
            throw e
        }
    }
}

internal suspend fun idRequest(args: JSONObject, launch: Launch, log: Audit): JSONObject {
    val method = args.getString("method").uppercase()
    val address = URI(args.getString("url"))
    if (!allowedRequest(address, method)) fail(Failure.DENIED)
    val raw = if (args.isNull("body")) "" else args.getString("body")
    require(raw.length <= 1_048_576)
    val body = if (method == "POST") raw.toRequestBody("application/json".toMediaType()) else null
    val request = Request.Builder().url(address.toASCIIString()).method(method, body)
        .header("Authorization", "#WebAppData=" + launch.signedData)
        .header("Origin", ORIGIN).header("Referer", "$ORIGIN/").header("User-Agent", "Lab ID").build()
    val began = SystemClock.elapsedRealtime()
    val call = network.newCall(request)
    return suspendCancellableCoroutine { continuation ->
        continuation.invokeOnCancellation { call.cancel() }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: java.io.IOException) {
                log.event(Audit.Event.API_ERROR, began = began)
                continuation.resumeWith(Result.failure(LabError(Failure.CONNECTION)))
            }

            override fun onResponse(call: Call, response: Response) {
                continuation.resumeWith(runCatching {
                    response.use {
                        val source = it.body.source()
                        require(!source.request(Wire.LIMIT + 1L))
                        val text = source.readUtf8()
                        val failed = !it.isSuccessful || runCatching { JSONObject(text).optString("status") == "failed" }.getOrDefault(false)
                        log.event(if (failed) Audit.Event.API_ERROR else Audit.Event.API, it.code, began)
                        // Preserve the actual HTTP and business status for the official UI.
                        JSONObject().put("status", it.code).put("body", text)
                    }
                })
            }
        })
    }
}

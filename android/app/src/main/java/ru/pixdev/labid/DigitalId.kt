package ru.pixdev.labid

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.SystemClock
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import kotlinx.coroutines.*
import org.json.JSONObject
import java.util.Base64

internal suspend fun qrBitmap(value: String): Bitmap = withContext(Dispatchers.Default) {
    val matrix = QRCodeWriter().encode(value, BarcodeFormat.QR_CODE, 720, 720,
        mapOf(EncodeHintType.MARGIN to 4, EncodeHintType.CHARACTER_SET to "UTF-8"))
    val width = matrix.width
    val pixels = IntArray(width * width) { i -> if (matrix[i % width, i / width]) Color.BLACK else Color.WHITE }
    Bitmap.createBitmap(pixels, width, width, Bitmap.Config.RGB_565)
}

internal suspend fun photoBitmap(vault: Vault): Bitmap? = withContext(Dispatchers.Default) {
    runCatching {
        val raw = vault.photo()?.substringAfter("base64,") ?: return@withContext null
        val data = Base64.getDecoder().decode(raw)
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, options)
        require(options.outWidth in 1..8192 && options.outHeight in 1..8192)
        options.inJustDecodeBounds = false; options.inSampleSize = 1
        while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 512) options.inSampleSize *= 2
        BitmapFactory.decodeByteArray(data, 0, data.size, options)
    }.getOrNull()
}

/** Bound to the active authenticated screen. Never persist a QR, a launch or a decrypted ID token. */
internal class DigitalId(private val launch: Launch, private val audit: Audit) {
    private suspend fun api(operation: String, token: String? = null): JSONObject {
        val args = JSONObject().put("url", "https://ext-api.max.ru/v3.1/digital-id/$operation")
            .put("method", if (token == null) "GET" else "POST")
        if (token != null) args.put("body", JSONObject().put("token", token).toString())
        val response = idRequest(args, launch, audit)
        return withContext(Dispatchers.Default) { idData(response) }
    }

    suspend fun display(vault: Vault, token: String, show: (Bitmap?, Long) -> Unit): Unit = coroutineScope {
        if (!isBound(api("security-status"), vault.device, vault.stamp())) fail(Failure.SETUP)
        if (api("authorization", token).opt("authorization_status") != true) fail(Failure.SETUP)
        var hide: Job? = null
        while (isActive) {
            val began = SystemClock.elapsedRealtime()
            val image = qrBitmap(validSession(api("user-qr", token)))
            if (!isFresh(began, SystemClock.elapsedRealtime())) fail(Failure.QR)
            hide?.cancel()
            show(image, began)
            hide = launch {
                delay(began + 15_000 - SystemClock.elapsedRealtime())
                show(null, 0)
            }
            delay(maxOf(1_000L, began + 10_000 - SystemClock.elapsedRealtime()))
        }
    }
}

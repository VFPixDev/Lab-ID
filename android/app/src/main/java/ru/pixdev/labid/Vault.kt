package ru.pixdev.labid

import android.content.Context
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG
import android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import android.os.SystemClock
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import java.util.Base64
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

private fun key(name: String, biometric: Boolean, create: Boolean): SecretKey {
    val provider = "AndroidKeyStore"
    val store = KeyStore.getInstance(provider).apply { load(null) }
    (store.getKey(name, null) as? SecretKey)?.let { return it }
    require(create)
    val builder = KeyGenParameterSpec.Builder(name, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
        .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
    if (biometric) builder.setUserAuthenticationRequired(true)
        .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        .setInvalidatedByBiometricEnrollment(true)
    return KeyGenerator.getInstance("AES", provider).run { init(builder.build()); generateKey() }
}

private fun cipher(key: SecretKey, sealed: ByteArray? = null): Cipher =
    Cipher.getInstance("AES/GCM/NoPadding").apply {
        if (sealed == null) init(Cipher.ENCRYPT_MODE, key)
        else {
            require(sealed.size >= 28)
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, sealed, 0, 12))
        }
    }

private fun Cipher.seal(bytes: ByteArray): ByteArray {
    require(iv.size == 12)
    return iv + doFinal(bytes)
}
private fun Cipher.open(bytes: ByteArray): ByteArray = doFinal(bytes, 12, bytes.size - 12)
private fun ByteArray.base64() = Base64.getEncoder().encodeToString(this)
private fun String.bytes() = Base64.getDecoder().decode(this)

/** One encrypted record. A failed read or write never replaces a saved login. */
internal class Vault(context: Context, private val log: Audit) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "lab-v1"))
    private val owner = Any()
    @Volatile private var current = JSONObject()
    val account: String? get() = current.opt("account") as? String
    val device: String get() = current.getString("device")
    val hasBiometry get() = current.has("box") && current.has("bio")
    fun stamp() = storedValue(current.optJSONObject("secure")?.opt("creation_timestamp::digitalId") as? String)
    fun photo() = storedValue(current.optJSONObject("web")?.opt("photo::digitalId") as? String) as? String
    fun webSeed(): String = current.optJSONObject("web")?.toString() ?: "{}"
    fun box(): ByteArray? = (current.opt("box") as? String)?.bytes()
    fun bio(): ByteArray = current.getString("bio").bytes()

    companion object {
        private val serial = Mutex()
        // Once a recreated activity reads the vault, reject edits from the previous instance.
        private var activeOwner: Any? = null
        private const val NAME = "lab.record.v1"
    }

    suspend fun load() = withContext(Dispatchers.IO) {
        serial.withLock {
            ensureActive()
            try {
                if (file.baseFile.exists()) {
                    require(file.baseFile.length() <= Wire.LIMIT + 28)
                    val sealed = file.readFully()
                    val data = cipher(key(NAME, false, false), sealed).open(sealed)
                    val record = JSONObject(String(data, Charsets.UTF_8))
                    require(record.getString("device").isNotBlank())
                    require(record.has("token") == record.has("account"))
                    current = record
                } else persist(JSONObject().put("device", UUID.randomUUID().toString()))
                activeOwner = owner
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { fail(Failure.STORE) }
        }
    }

    private suspend fun persist(record: JSONObject) {
        val began = SystemClock.elapsedRealtime()
        val data = record.toString().toByteArray()
        require(data.size <= Wire.LIMIT)
        val sealed = cipher(key(NAME, false, !file.baseFile.exists())).seal(data)
        // Cancellation is honored through encryption. Once started, finish or roll back atomically.
        currentCoroutineContext().ensureActive()
        val stream = file.startWrite()
        try {
            stream.write(sealed)
            file.finishWrite(stream)
        } catch (e: Exception) {
            file.failWrite(stream)
            throw e
        }
        check(file.readFully().contentEquals(sealed))
        current = record
        log.event(Audit.Event.SAVE, began = began)
    }

    private suspend fun update(
        expected: String?, failure: Failure, change: (JSONObject) -> JSONObject?
    ) = withContext(Dispatchers.IO) {
        serial.withLock {
            ensureActive()
            if (owner !== activeOwner || account != expected) fail(Failure.DENIED)
            try {
                val next = change(current) ?: return@withLock
                persist(next)
            } catch (e: CancellationException) { throw e }
            catch (e: LabError) { throw e }
            catch (_: Exception) { fail(failure) }
        }
    }

    private suspend fun edit(expected: String, change: (JSONObject) -> Unit) =
        update(expected, Failure.STORE) { JSONObject(it.toString()).also(change) }

    suspend fun savedLogin(expected: String): LoginAttempt = serial.withLock {
        currentCoroutineContext().ensureActive()
        if (owner !== activeOwner || account != expected) fail(Failure.DENIED)
        val token = current.opt("token") as? String ?: fail(Failure.STORE)
        if (token.isBlank() || token.length > 8192) fail(Failure.STORE)
        LoginAttempt(expected, token)
    }

    suspend fun saveLogin(attempt: LoginAttempt, accepted: String) =
        update(attempt.account, Failure.SAVE_LOGIN) { attempt.updated(it, accepted) }

    suspend fun logout(account: String) {
        edit(account) { record ->
            record.keys().asSequence().toList().filter { it != "device" }.forEach { record.remove(it) }
        }
        withContext(Dispatchers.IO) {
            runCatching { KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.deleteEntry("lab.bio.$account") }
        }
        log.event(Audit.Event.LOGOUT)
    }

    suspend fun saveBio(account: String, box: ByteArray, token: ByteArray?) = edit(account) {
        it.put("box", box.base64())
        if (token == null) it.remove("bio") else it.put("bio", token.base64())
    }

    suspend fun storage(account: String, space: String, operation: String, args: JSONObject): JSONObject {
        if (account != this.account) fail(Failure.DENIED)
        val name = args.optString("key")
        if (operation != "Clear") {
            require(name.isNotEmpty() && name.length <= 512 && name !in setOf("__proto__", "prototype", "constructor"))
            if (space == "web") require(name in webKeys)
        }
        if (operation == "GetKey") {
            val value = current.optJSONObject(space)?.opt(name) as? String
            return if (value != null) JSONObject().put("value", value)
            else JSONObject().put("error", JSONObject().put("code", "client.${space}_storage_get_key.not_found"))
        }
        edit(account) { record ->
            val bucket = record.optJSONObject(space) ?: JSONObject()
            if (operation == "Clear") record.remove(space)
            else {
                require(operation == "SaveKey" && args.has("value"))
                if (args.isNull("value")) bucket.remove(name) else {
                    val value = args.get("value") as String
                    require(value.length <= if (space == "web") 2097152 else 524288)
                    require(bucket.has(name) || bucket.length() < 100)
                    bucket.put(name, value)
                }
                record.put(space, bucket)
            }
        }
        return JSONObject()
    }

    private val webKeys = setOf("photo::digitalId", "photo", "snapshot::digitalId",
        "onboarding_finished::digitalId", "nfc_broadcast_enabled::digitalId", "documents_data_urls::digitalId",
        "documents_raw_envelope::digitalId", "documents_normalized_fallback::digitalId",
        "documents_data::digitalId", "documents_data_url::digitalId", "tmp_benefit_consent_hash::digitalId")
}

/** Owned by a single opening of the ID page. Preparation and WebApp auth share one real prompt. */
internal class Unlock(private val context: Context, private val vault: Vault, private val account: String) {
    private val manager = context.getSystemService(BiometricManager::class.java)
    private var secret: ByteArray? = null
    private var box: ByteArray? = null
    private var expires = 0L
    private var canRead = false
    val canUseCard get() = canRead && vault.hasBiometry
    private var canClear = false
    private var busy = false
    var entering = false
        private set
    private var expiry: Job? = null
    private fun available(flags: Int) = manager.canAuthenticate(flags) == BiometricManager.BIOMETRIC_SUCCESS

    fun clear() {
        expiry?.cancel()
        secret?.fill(0)
        secret = null
        expires = 0
        canRead = false
        canClear = false
    }

    private suspend fun authenticate(crypto: Cipher?): Cipher? {
        val flags = if (crypto == null) BIOMETRIC_STRONG or DEVICE_CREDENTIAL else BIOMETRIC_STRONG
        if (!available(flags)) fail(Failure.SCREEN_LOCK)
        val builder = BiometricPrompt.Builder(context).setTitle("Открыть Цифровой ID").setAllowedAuthenticators(flags)
        return suspendCancellableCoroutine { continuation ->
            val signal = CancellationSignal()
            continuation.invokeOnCancellation { signal.cancel() }
            fun deny() {
                if (continuation.isActive) continuation.resumeWith(Result.failure(LabError(Failure.LOCKED)))
            }
            if (crypto != null) builder.setNegativeButton("Отмена", context.mainExecutor) { _, _ -> deny() }
            val callback = object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) = deny()
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    if (continuation.isActive) continuation.resumeWith(Result.success(result.cryptoObject?.cipher))
                }
            }
            val prompt = builder.build()
            if (crypto == null) prompt.authenticate(signal, context.mainExecutor, callback)
            else prompt.authenticate(BiometricPrompt.CryptoObject(crypto), signal, context.mainExecutor, callback)
        }
    }

    suspend fun enter(scope: CoroutineScope, usePin: Boolean) {
        entering = true
        try {
            if (vault.hasBiometry && !usePin && available(BIOMETRIC_STRONG)) grant(scope)
            else authenticate(null)
        } finally { entering = false }
    }

    /** The native path consumes the initial grant exactly once or stops. */
    suspend fun takeToken(scope: CoroutineScope): String {
        if (!canRead || secret == null || SystemClock.elapsedRealtime() >= expires) fail(Failure.LOCKED)
        return try { handle(scope, "RequestAuth", JSONObject()).getString("token") }
        finally { clear() }
    }

    private suspend fun grant(scope: CoroutineScope) {
        clear()
        val old = vault.box()
        val crypto = withContext(Dispatchers.IO) { cipher(key("lab.bio.$account", true, old == null), old) }
        val verified = authenticate(crypto) ?: fail(Failure.LOCKED)
        if (verified !== crypto || account != vault.account) fail(Failure.LOCKED)
        if (old == null) {
            val bytes = ByteArray(32).apply { SecureRandom().nextBytes(this) }
            box = verified.seal(bytes)
            secret = bytes
        } else {
            secret = verified.open(old)
            box = old
        }
        expires = SystemClock.elapsedRealtime() + 30_000
        canRead = true
        canClear = true
        expiry = scope.launch { delay(30_000); clear() }
    }

    private fun info(): JSONObject {
        val supported = available(BIOMETRIC_STRONG)
        val requested = vault.box() != null
        return JSONObject().put("available", supported).put("deviceId", vault.device).put("type", "unknown")
            .put("accessRequested", requested).put("accessGranted", supported && requested)
            .put("tokenSaved", vault.hasBiometry)
    }

    suspend fun handle(scope: CoroutineScope, type: String, args: JSONObject): JSONObject {
        if (type == "GetInfo") return info()
        if (busy || account != vault.account) fail(Failure.LOCKED)
        require(type in setOf("RequestAccess", "RequestAuth", "UpdateToken"))
        busy = true
        try {
            if (secret == null || SystemClock.elapsedRealtime() >= expires || (type == "RequestAuth" && !canRead)) grant(scope)
            val key = SecretKeySpec(requireNotNull(secret), "AES")
            val wrapped = requireNotNull(box)
            if (type == "RequestAccess") {
                if (vault.box() == null) vault.saveBio(account, wrapped, null)
                return info()
            }
            if (type == "RequestAuth") {
                canRead = false
                if (!vault.hasBiometry) fail(Failure.LOCKED)
                val sealed = vault.bio()
                val plain = cipher(key, sealed).open(sealed)
                return JSONObject().put("token", String(plain, Charsets.UTF_8)).also { plain.fill(0) }
            }
            require(args.has("token"))
            val value = if (args.isNull("token")) "" else args.get("token") as String
            require(value.length <= 8192)
            canRead = false
            if (value.isEmpty()) {
                require(canClear)
                canClear = false
                vault.saveBio(account, wrapped, null)
            } else {
                vault.saveBio(account, wrapped, cipher(key).seal(value.toByteArray()))
                clear()
            }
            return JSONObject().put("status", if (value.isEmpty()) "removed" else "updated")
        } finally { busy = false }
    }
}

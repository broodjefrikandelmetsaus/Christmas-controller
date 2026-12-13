package nl.christmaspremium.christmas_premium_hue

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.util.Base64
import android.util.Log
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.core.app.NotificationCompat
import java.net.URL
import java.net.URLEncoder
import java.security.KeyStore
import java.security.SecureRandom
import java.security.cert.X509Certificate
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.ThreadLocalRandom
import java.util.concurrent.TimeUnit
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManager
import javax.net.ssl.X509TrustManager

class HueEffectService : Service() {
    companion object {
        const val ACTION_START = "nl.christmaspremium.hue.START"
        const val ACTION_UPDATE = "nl.christmaspremium.hue.UPDATE"
        const val ACTION_STOP = "nl.christmaspremium.hue.STOP"
        const val EXTRA_BRIDGE_IP = "bridgeIp"
        const val EXTRA_USERNAME = "username"
        const val EXTRA_SPEED = "speed"
        const val EXTRA_MIX = "mix"

        private const val TAG = "ChristmasHueService"
        private const val CHANNEL_ID = "christmas_premium_effect"
        private const val NOTIFICATION_ID = 2401
        private const val PREFS = "christmas_controller"
        private const val KEY_ALIAS = "christmas_premium_hue_service_key"

        // These are the only lights this service is allowed to change.
        private val lightIds = listOf("2", "7", "16", "18", "21", "27", "28", "29")
        private val groups = listOf(
            listOf("16", "18"),
            listOf("2", "7", "21"),
            listOf("27", "28", "29")
        )
    }

    private data class HueColor(val hue: Int, val saturation: Int, val brightness: Int)

    private val palette = listOf(
        HueColor(8500, 190, 205),    // warm gold
        HueColor(0, 245, 190),       // deep red
        HueColor(25500, 220, 185),   // evergreen
        HueColor(10500, 145, 170)    // soft champagne
    )

    private lateinit var executor: ScheduledExecutorService
    private var loop: ScheduledFuture<*>? = null
    private var phase = 0
    private var tickCount = 0
    private var mixMode = false
    private var speed = 1.0
    private var bridgeIp = "192.168.178.59"
    private var username = ""

    override fun onCreate() {
        super.onCreate()
        executor = Executors.newSingleThreadScheduledExecutor()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action ?: ACTION_START) {
            ACTION_STOP -> {
                stopAndRestore()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                readConfiguration(intent)
                if (loop != null) scheduleLoop()
                return START_STICKY
            }
            ACTION_START -> {
                readConfiguration(intent)
                startForeground(NOTIFICATION_ID, buildNotification())
                getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                    .putBoolean("running", true).apply()
                scheduleLoop()
                return START_STICKY
            }
        }
        return START_STICKY
    }

    private fun readConfiguration(intent: Intent?) {
        val preferences = getSharedPreferences(PREFS, MODE_PRIVATE)
        bridgeIp = intent?.getStringExtra(EXTRA_BRIDGE_IP)
            ?: preferences.getString("bridgeIp", bridgeIp)
            ?: bridgeIp
        val suppliedUsername = intent?.getStringExtra(EXTRA_USERNAME)
        username = suppliedUsername
            ?: decryptUsername(preferences.getString("username_enc", null))
            ?: username
        speed = (intent?.getDoubleExtra(EXTRA_SPEED, -1.0) ?: -1.0)
            .takeIf { it > 0.0 }
            ?: preferences.getFloat("speed", 1.0f).toDouble()
        mixMode = intent?.getBooleanExtra(EXTRA_MIX, preferences.getBoolean("mix", false))
            ?: preferences.getBoolean("mix", false)
        val editor = preferences.edit()
            .putString("bridgeIp", bridgeIp)
            .putFloat("speed", speed.toFloat())
            .putBoolean("mix", mixMode)
            .remove("username")
        if (!suppliedUsername.isNullOrBlank()) {
            try {
                editor.putString("username_enc", encryptUsername(suppliedUsername))
            } catch (error: Exception) {
                Log.e(TAG, "Could not securely persist the Hue API username.", error)
            }
        }
        editor.apply()
    }


    private fun getOrCreateSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore")
        keyStore.load(null)
        val existing = keyStore.getKey(KEY_ALIAS, null)
        if (existing is SecretKey) return existing

        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore"
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    private fun encryptUsername(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv + encrypted, Base64.NO_WRAP)
    }

    private fun decryptUsername(encoded: String?): String? {
        if (encoded.isNullOrBlank()) return null
        return try {
            val payload = Base64.decode(encoded, Base64.NO_WRAP)
            if (payload.size <= 12) return null
            val iv = payload.copyOfRange(0, 12)
            val encrypted = payload.copyOfRange(12, payload.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(
                Cipher.DECRYPT_MODE,
                getOrCreateSecretKey(),
                GCMParameterSpec(128, iv)
            )
            String(cipher.doFinal(encrypted), Charsets.UTF_8)
        } catch (error: Exception) {
            Log.e(TAG, "Could not decrypt the saved Hue API username.", error)
            null
        }
    }

    private fun scheduleLoop() {
        loop?.cancel(false)
        val intervalMs = (3000.0 / speed.coerceIn(0.5, 2.5))
            .toLong().coerceIn(1200L, 6000L)
        loop = executor.scheduleWithFixedDelay(
            { runEffectSafely() },
            0L,
            intervalMs,
            TimeUnit.MILLISECONDS
        )
    }

    private fun runEffectSafely() {
        try {
            if (!isPrivateIpv4(bridgeIp) || username.isBlank()) {
                Log.w(TAG, "Hue configuration is missing or not a private IPv4 address.")
                return
            }
            if (mixMode) applyMixedColors() else applyGroupedColors()
        } catch (error: Exception) {
            Log.e(TAG, "Effect update failed; the next cycle will retry.", error)
        }
    }

    private fun applyGroupedColors() {
        val phaseOffset = phase
        groups.forEachIndexed { groupIndex, group ->
            val color = palette[(phaseOffset + groupIndex) % palette.size]
            val breathingOffset = if (tickCount % 2 == 0) 12 else -12
            val brightness = (color.brightness + breathingOffset).coerceIn(90, 254)
            group.forEach { id ->
                putLightState(id, color.copy(brightness = brightness))
            }
        }
        tickCount += 1
        if (tickCount % 2 == 0) phase = (phase + 1) % palette.size
    }

    private fun applyMixedColors() {
        lightIds.forEach { id ->
            val color = palette[ThreadLocalRandom.current().nextInt(palette.size)]
            val variation = ThreadLocalRandom.current().nextInt(-22, 23)
            putLightState(id, color.copy(
                brightness = (color.brightness + variation).coerceIn(90, 254)
            ))
        }
        tickCount += 1
    }

    private fun putLightState(id: String, color: HueColor) {
        val body = """{"on":true,"bri":${color.brightness},"hue":${color.hue},"sat":${color.saturation},"transitiontime":${transitionTime()}}"""
        request("PUT", "/lights/$id/state", body)
    }

    private fun transitionTime(): Int {
        val scaled = (22.0 / speed.coerceIn(0.5, 2.5)).toInt()
        return scaled.coerceIn(8, 45)
    }

    private fun stopAndRestore() {
        loop?.cancel(false)
        loop = null
        executor.execute {
            try {
                if (isPrivateIpv4(bridgeIp) && username.isNotBlank()) {
                    // Restore only these eight lights to warm cream, at about 55% brightness.
                    val warmCream = HueColor(9000, 105, 140)
                    lightIds.forEach { id ->
                        try {
                            putLightState(id, warmCream)
                        } catch (lightError: Exception) {
                            // Keep restoring the remaining participating lights if one bulb is offline.
                            Log.e(TAG, "Restore failed for participating Hue light $id.", lightError)
                        }
                    }
                }
            } catch (error: Exception) {
                Log.e(TAG, "Could not restore all Christmas lights.", error)
            } finally {
                getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                    .putBoolean("running", false).apply()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
    }

    private fun request(method: String, path: String, body: String): String {
        val safeHost = bridgeIp
        if (!isPrivateIpv4(safeHost)) {
            throw IllegalArgumentException("Only a private IPv4 Hue Bridge address is allowed.")
        }
        val encodedUser = URLEncoder.encode(username, "UTF-8")
        val url = URL("https://$safeHost/api/$encodedUser$path")
        val connection = url.openConnection() as HttpsURLConnection
        val trustManager = object : X509TrustManager {
            override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
            override fun checkClientTrusted(chain: Array<out X509Certificate>, authType: String) = Unit
            override fun checkServerTrusted(chain: Array<out X509Certificate>, authType: String) = Unit
        }
        val sslContext = SSLContext.getInstance("TLS")
        sslContext.init(null, arrayOf<TrustManager>(trustManager), SecureRandom())
        connection.sslSocketFactory = sslContext.socketFactory
        connection.hostnameVerifier = HostnameVerifier { _, _ -> true }
        connection.requestMethod = method
        connection.connectTimeout = 1800
        connection.readTimeout = 1800
        connection.setRequestProperty("Content-Type", "application/json")
        connection.doOutput = true
        connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
        val responseCode = connection.responseCode
        val stream = if (responseCode in 200..299) connection.inputStream else connection.errorStream
        val response = stream?.bufferedReader()?.use { it.readText() } ?: ""
        connection.disconnect()
        if (responseCode !in 200..299) {
            throw IllegalStateException("Hue Bridge returned HTTP $responseCode: $response")
        }
        return response
    }

    private fun isPrivateIpv4(value: String): Boolean {
        val parts = value.split(".")
        if (parts.size != 4) return false
        val numbers = parts.map { it.toIntOrNull() ?: return false }
        if (numbers.any { it !in 0..255 }) return false
        return numbers[0] == 10 ||
            (numbers[0] == 172 && numbers[1] in 16..31) ||
            (numbers[0] == 192 && numbers[1] == 168)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Christmas Premium verlichting",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Melding wanneer de Hue-kerstanimatie actief is."
                setShowBadge(false)
            }
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val openApp = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, openApp,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("Christmas Premium")
            .setContentText("De Hue-kerstanimatie blijft actief. Open de app om te stoppen.")
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Keep the foreground service alive when the app is swiped away from Recents.
        super.onTaskRemoved(rootIntent)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        loop?.cancel(false)
        if (::executor.isInitialized) executor.shutdownNow()
        // Do not clear the running flag here: Android may recreate a sticky service.
        super.onDestroy()
    }
}

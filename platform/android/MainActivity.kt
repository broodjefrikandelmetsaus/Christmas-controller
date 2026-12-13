package nl.christmaspremium.christmas_premium_hue

import android.Manifest
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "nl.christmaspremium.hue/service"
    private val preferencesName = "christmas_controller"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        requestNotificationPermissionIfNeeded()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        ContextCompat.startForegroundService(
                            this, serviceIntent(HueEffectService.ACTION_START, call)
                        )
                        result.success(true)
                    }
                    "configure" -> {
                        startService(serviceIntent(HueEffectService.ACTION_UPDATE, call))
                        result.success(true)
                    }
                    "stop" -> {
                        val intent = Intent(this, HueEffectService::class.java)
                            .setAction(HueEffectService.ACTION_STOP)
                        startService(intent)
                        result.success(true)
                    }
                    "status" -> {
                        val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val serviceIsAlive = manager.getRunningServices(Int.MAX_VALUE).any {
                            it.service.className == HueEffectService::class.java.name
                        }
                        val preferences = getSharedPreferences(preferencesName, Context.MODE_PRIVATE)
                        val savedAsRunning = preferences.getBoolean("running", false)
                        val actual = serviceIsAlive && savedAsRunning
                        if (!actual && savedAsRunning) {
                            preferences.edit().putBoolean("running", false).apply()
                        }
                        result.success(actual)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun serviceIntent(
        action: String,
        call: io.flutter.plugin.common.MethodCall
    ): Intent {
        val intent = Intent(this, HueEffectService::class.java).setAction(action)
        call.argument<String>("bridgeIp")?.let {
            intent.putExtra(HueEffectService.EXTRA_BRIDGE_IP, it)
        }
        call.argument<String>("username")?.let {
            intent.putExtra(HueEffectService.EXTRA_USERNAME, it)
        }
        call.argument<Double>("speed")?.let {
            intent.putExtra(HueEffectService.EXTRA_SPEED, it)
        }
        call.argument<Boolean>("mix")?.let {
            intent.putExtra(HueEffectService.EXTRA_MIX, it)
        }
        return intent
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 712)
        }
    }
}

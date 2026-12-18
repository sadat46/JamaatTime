package com.sadat.jamaattime

import android.view.WindowManager
import com.sadat.jamaattime.autovibration.AutoVibrationPlugin
import com.sadat.jamaattime.familysafety.FamilySafetyChannel
import com.sadat.jamaattime.qibla.QiblaCompassChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "jamaat_time/screen_awake"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Cheap and idempotent (KEEP policy). Doing it on every launch is what
        // recovers users whose periodic work was cancelled by the system or was
        // never enqueued because they placed the widget on an older build.
        BackgroundWork.ensureScheduled(applicationContext)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeepScreenOn" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        BatteryOptimizationChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        ExactAlarmSettingsChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        AutoVibrationPlugin(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        FamilySafetyChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        QiblaCompassChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
    }
}

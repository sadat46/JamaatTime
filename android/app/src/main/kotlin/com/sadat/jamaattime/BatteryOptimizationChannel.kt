package com.sadat.jamaattime

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class BatteryOptimizationChannel(messenger: BinaryMessenger, private val context: Context) {

    companion object {
        const val CHANNEL_NAME = "jamaat_time/battery_optimization"

        // The "App launch" page on Honor (MagicOS) and Huawei (EMUI).
        private val APP_LAUNCH_PAGES = listOf("com.hihonor.systemmanager", "com.huawei.systemmanager")
            .flatMap { pkg ->
                listOf(
                    "startupmgr.ui.StartupNormalAppListActivity",
                    "appcontrol.activity.StartupAppControlActivity",
                ).map { ComponentName(pkg, "$pkg.$it") }
            }
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isIgnoring" -> result.success(isIgnoringBatteryOptimizations())
                "requestExemption" -> {
                    requestExemption()
                    result.success(null)
                }
                "openSettings" -> {
                    val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(intent)
                    result.success(null)
                }
                "openAppLaunchSettings" -> {
                    openAppLaunchSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun openAppLaunchSettings() {
        for (page in APP_LAUNCH_PAGES) {
            try {
                context.startActivity(
                    Intent().setComponent(page).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                return
            } catch (_: Exception) {
                // Missing or not exported on this OS version: try the next one.
            }
        }
        context.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.parse("package:${context.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return false
        return pm.isIgnoringBatteryOptimizations(context.packageName)
    }

    private fun requestExemption() {
        // Direct exemption prompt — only allowed because the widget needs reliable
        // alarm delivery; Samsung's "Sleeping apps" still requires manual user action.
        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
            .setData(Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (_: Exception) {
            val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(fallback)
        }
    }
}

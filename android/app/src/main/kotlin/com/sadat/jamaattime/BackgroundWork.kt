package com.sadat.jamaattime

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit

/**
 * Owns the periodic background work that keeps reminders and the widget alive
 * while the user never opens the app.
 *
 * Everything this app schedules is armed from Dart, so if no Dart isolate runs
 * the alarms simply run out and the app goes silent. These workers exist to
 * guarantee the isolate runs even when the widget's own boundary alarm is
 * throttled by OEM battery management.
 */
object BackgroundWork {
    private const val TAG = "JT_BGWORK"

    const val DAILY_REARM_WORK = "daily_rearm"
    const val WIDGET_MAINTENANCE_WORK = "widget_maintenance"

    // Twice a day, so a single throttled run still leaves one chance to re-arm
    // before the horizon starts eating into its safety margin.
    private const val REARM_INTERVAL_HOURS = 12L
    private const val MAINTENANCE_INTERVAL_HOURS = 6L

    private const val HOME_WIDGET_BACKGROUND_ACTION =
        "es.antonborri.home_widget.action.BACKGROUND"
    private const val HOME_WIDGET_BACKGROUND_RECEIVER =
        "es.antonborri.home_widget.HomeWidgetBackgroundReceiver"
    private const val BOUNDARY_URI = "homewidget://boundary"
    private const val REQ_DART_REFRESH = 3

    /**
     * Idempotent — safe to call from every entry point. Uses KEEP so an already
     * scheduled chain is never restarted (which would reset its period).
     *
     * Must be called from app start and BOOT_COMPLETED, not only from
     * [PrayerWidgetProvider.onEnabled]: that fires only when the *first* widget
     * is ever added, so users who placed the widget on an older build — or who
     * have no widget at all but still want reminders — would never get it.
     */
    fun ensureScheduled(context: Context) {
        try {
            val wm = WorkManager.getInstance(context)
            wm.enqueueUniquePeriodicWork(
                DAILY_REARM_WORK,
                ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequest.Builder(
                    DailyRearmWorker::class.java,
                    REARM_INTERVAL_HOURS,
                    TimeUnit.HOURS,
                ).build(),
            )
            wm.enqueueUniquePeriodicWork(
                WIDGET_MAINTENANCE_WORK,
                ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequest.Builder(
                    WidgetMaintenanceWorker::class.java,
                    MAINTENANCE_INTERVAL_HOURS,
                    TimeUnit.HOURS,
                ).build(),
            )
            Log.i(TAG, "periodic work ensured")
        } catch (t: Throwable) {
            Log.w(TAG, "Failed to enqueue periodic work", t)
        }
    }

    /**
     * Wakes the Dart background isolate, which recomputes prayer times, re-arms
     * every notification and vibration alarm, and rewrites the widget payload.
     * See `backgroundCallback` in lib/services/widget_service.dart.
     */
    fun triggerDartRefresh(context: Context) {
        val intent = Intent(HOME_WIDGET_BACKGROUND_ACTION)
            .setComponent(ComponentName(context, HOME_WIDGET_BACKGROUND_RECEIVER))
            .setData(Uri.parse(BOUNDARY_URI))
        val pi = PendingIntent.getBroadcast(
            context,
            REQ_DART_REFRESH,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        try {
            pi.send()
            Log.i(TAG, "triggered Dart refresh")
        } catch (e: PendingIntent.CanceledException) {
            Log.w(TAG, "Dart refresh PI cancelled", e)
        }
    }
}

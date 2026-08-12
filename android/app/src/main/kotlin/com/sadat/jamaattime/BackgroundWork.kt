package com.sadat.jamaattime

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequest
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.WorkRequest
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
    const val REARM_NOW_WORK = "rearm_now"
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
     * Idempotent — safe to call from every entry point.
     *
     * The re-arm chain uses UPDATE, not KEEP: WorkSpecs persist the worker
     * class name, so devices that enqueued the retired DailyRearmWorker would
     * otherwise keep running it forever. UPDATE swaps the spec in place while
     * preserving the already-scheduled next run time. The maintenance chain is
     * unchanged and stays on KEEP so its period is never reset.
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
                ExistingPeriodicWorkPolicy.UPDATE,
                PeriodicWorkRequest.Builder(
                    RearmWorker::class.java,
                    REARM_INTERVAL_HOURS,
                    TimeUnit.HOURS,
                ).setBackoffCriteria(
                    BackoffPolicy.EXPONENTIAL,
                    WorkRequest.MIN_BACKOFF_MILLIS,
                    TimeUnit.MILLISECONDS,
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
     * One-shot immediate re-arm. Used after boot and app update, when every
     * AlarmManager entry has just been wiped and waiting up to 12h for the
     * periodic chain would leave the phone silent — the notification plugin's
     * boot receiver restores its own alarms natively, but the auto-vibration
     * alarms can only come back through a Dart re-arm.
     */
    fun runRearmNow(context: Context) {
        try {
            WorkManager.getInstance(context).enqueueUniqueWork(
                REARM_NOW_WORK,
                ExistingWorkPolicy.KEEP,
                OneTimeWorkRequest.Builder(RearmWorker::class.java)
                    .setBackoffCriteria(
                        BackoffPolicy.EXPONENTIAL,
                        WorkRequest.MIN_BACKOFF_MILLIS,
                        TimeUnit.MILLISECONDS,
                    ).build(),
            )
            Log.i(TAG, "one-shot rearm enqueued")
        } catch (t: Throwable) {
            Log.w(TAG, "Failed to enqueue one-shot rearm", t)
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

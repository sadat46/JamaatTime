package com.sadat.jamaattime

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters

/// Periodic safety net for the widget.
///
/// Repainting alone is not enough: when the stored payload has expired, every
/// repaint renders the same dead data. So this also asks the owned engine for
/// fresh data, which is the only path that can actually rewrite the payload.
///
/// The division of labour is deliberate. The hourly stale alarm in
/// [PrayerWidgetProvider] only repaints — cheap, Kotlin-only, and it picks up
/// any payload written in the meantime. Requesting new data lives here, so a
/// fully broken device spins up at most ~4 engines a day instead of 24.
class WidgetMaintenanceWorker(ctx: Context, params: WorkerParameters)
    : CoroutineWorker(ctx, params) {

    override suspend fun doWork(): Result {
        val ctx = applicationContext
        val appWidgetManager = AppWidgetManager.getInstance(ctx)
        val widgetIds = appWidgetManager.getAppWidgetIds(
            ComponentName(ctx, PrayerWidgetProvider::class.java)
        )
        if (widgetIds.isEmpty()) {
            return Result.success()
        }

        try {
            val prefs = WidgetPrefs.of(ctx)
            val raw = WidgetPrefs.readRawSchedule(prefs)
            val now = System.currentTimeMillis()
            val todayMidnight = WidgetState.localMidnightEpoch(now)
            // Mirror onUpdate: judge staleness against what the ring can still
            // supply, not against the raw stored day.
            val effective = WidgetState.promoteNextDayIfAvailable(raw, todayMidnight) ?: raw
            if (WidgetState.isPayloadStale(now, effective, todayMidnight)) {
                Log.i(
                    TAG,
                    "payload stale computeDay=${effective.computeDay} " +
                        "todayMidnight=$todayMidnight ringDays=${effective.horizon.size} " +
                        "- requesting rearm"
                )
                BackgroundWork.runRearmNow(ctx)
            }
        } catch (t: Throwable) {
            // Never let the diagnosis stop the repaint below.
            Log.w(TAG, "stale check failed", t)
        }

        val intent = Intent(ctx, PrayerWidgetProvider::class.java)
            .setAction(PrayerWidgetProvider.ACTION_BOUNDARY_TICK)
        ctx.sendBroadcast(intent)
        return Result.success()
    }

    private companion object {
        private const val TAG = "JT_BGWORK"
    }
}

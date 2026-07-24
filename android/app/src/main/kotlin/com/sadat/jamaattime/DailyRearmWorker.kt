package com.sadat.jamaattime

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters

/**
 * Periodically wakes the Dart isolate so notifications, vibration windows and
 * widget data get re-armed without the user opening the app.
 *
 * Deliberately does **not** check whether a widget is placed: reminders matter
 * to users with no widget on their home screen too. That check belongs to
 * [WidgetMaintenanceWorker], which only repaints the widget.
 */
class DailyRearmWorker(ctx: Context, params: WorkerParameters) :
    CoroutineWorker(ctx, params) {

    override suspend fun doWork(): Result {
        BackgroundWork.triggerDartRefresh(applicationContext)
        return Result.success()
    }
}

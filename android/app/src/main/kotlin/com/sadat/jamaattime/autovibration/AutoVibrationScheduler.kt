package com.sadat.jamaattime.autovibration

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.sadat.jamaattime.HonorPower
import com.sadat.jamaattime.MainActivity

/**
 * Thin wrapper over AlarmManager that schedules ringer-mode start/end events
 * around each jamaat time. Two alarms per prayer; stable request codes so a
 * subsequent schedule() call replaces the prior set.
 */
object AutoVibrationScheduler {
    private const val TAG = "AutoVibrationScheduler"

    const val ACTION_START = "com.sadat.jamaattime.autovibration.START"
    const val ACTION_END = "com.sadat.jamaattime.autovibration.END"
    const val EXTRA_PRAYER = "prayer"

    private val PRAYER_ORDER = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")
    private const val REQ_BASE = 3100

    /** Must match NotificationIds.horizonDays on the Dart side. */
    const val HORIZON_DAYS = 7

    data class Window(
        val prayer: String,
        val startEpoch: Long,
        val endEpoch: Long,
        val dayOffset: Int = 0,
    )

    fun schedule(context: Context, windows: List<Window>) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return

        val now = System.currentTimeMillis()
        val live = windows.mapNotNull { w ->
            val idx = PRAYER_ORDER.indexOf(w.prayer.lowercase())
            when {
                idx < 0 -> {
                    Log.w(TAG, "skip unknown prayer=${w.prayer}")
                    null
                }
                w.dayOffset !in 0 until HORIZON_DAYS -> {
                    Log.w(TAG, "skip out-of-horizon day=${w.dayOffset} prayer=${w.prayer}")
                    null
                }
                w.endEpoch <= now -> null
                else -> idx to w
            }
        }

        // Only clear slots we are not about to re-arm. FLAG_UPDATE_CURRENT already
        // replaces an alarm at the same request code atomically, so a blanket cancel
        // buys nothing and opens a window where an alarm that is due-but-not-yet-
        // delivered (OEM alarm alignment can defer one by minutes) is lost for good.
        val keep = HashSet<Int>(live.size * 2)
        for ((idx, w) in live) {
            if (w.startEpoch > now) keep.add(requestCode(w.dayOffset, idx, ACTION_START))
            keep.add(requestCode(w.dayOffset, idx, ACTION_END))
        }
        cancelAll(context, am, keep)

        for ((idx, w) in live) {
            if (w.startEpoch > now) {
                setAlarm(context, am, w.dayOffset, idx, ACTION_START, w.prayer, w.startEpoch)
            } else if (!AutoVibrationRinger.hasSnapshot(context, w.prayer)) {
                // Window is already open and START never ran — it was missed, or this
                // very reschedule raced it (app opened seconds into the window). Apply
                // it inline; the END alarm below still restores the ringer.
                Log.i(TAG, "apply START inline prayer=${w.prayer} day=${w.dayOffset}")
                AutoVibrationRinger.applyStart(context, w.prayer)
            }
            setAlarm(context, am, w.dayOffset, idx, ACTION_END, w.prayer, w.endEpoch)
        }
    }

    fun cancelAll(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        cancelAll(context, am, emptySet())
    }

    /** Cancels every slot in the request-code space except those in [keep]. */
    private fun cancelAll(context: Context, am: AlarmManager, keep: Set<Int>) {
        for (day in 0 until HORIZON_DAYS) {
            for (idx in PRAYER_ORDER.indices) {
                for (action in listOf(ACTION_START, ACTION_END)) {
                    if (requestCode(day, idx, action) in keep) continue
                    am.cancel(buildPi(context, day, idx, action, PRAYER_ORDER[idx]))
                }
            }
        }
    }

    private fun setAlarm(
        context: Context,
        am: AlarmManager,
        day: Int,
        idx: Int,
        action: String,
        prayer: String,
        fireAt: Long,
    ) {
        val pi = buildPi(context, day, idx, action, prayer)
        val canExact =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
        val mode = try {
            if (canExact && HonorPower.holdsExactAlarms) {
                am.setAlarmClock(AlarmManager.AlarmClockInfo(fireAt, openAppPi(context)), pi)
                "alarmClock"
            } else if (canExact) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pi)
                "exact"
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pi)
                "inexact"
            }
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pi)
            "inexact_fallback"
        }
        Log.i(TAG, "scheduled action=$action prayer=$prayer day=$day fireAt=$fireAt mode=$mode")
    }

    /** What a tap on the system's "next alarm" label opens. */
    private fun openAppPi(context: Context): PendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    // 3100..3169: REQ_BASE + day*10 + prayerIndex*2 + start|end. Day 0 keeps
    // the historical 3100-3109 codes so an upgrade still cancels old alarms.
    private fun requestCode(day: Int, idx: Int, action: String): Int =
        REQ_BASE + day * 10 + idx * 2 + if (action == ACTION_START) 0 else 1

    private fun buildPi(
        context: Context,
        day: Int,
        idx: Int,
        action: String,
        prayer: String,
    ): PendingIntent {
        val req = requestCode(day, idx, action)
        val intent = Intent(context, AutoVibrationReceiver::class.java)
            .setAction(action)
            .putExtra(EXTRA_PRAYER, prayer)
        return PendingIntent.getBroadcast(
            context,
            req,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

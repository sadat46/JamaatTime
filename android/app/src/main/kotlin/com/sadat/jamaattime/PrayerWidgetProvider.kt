package com.sadat.jamaattime

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.work.WorkManager

class PrayerWidgetProvider : AppWidgetProvider() {

    companion object {
        private const val TAG = "PrayerWidgetProvider"

        const val ACTION_BOUNDARY_TICK = "com.sadat.jamaattime.action.BOUNDARY_TICK"

        // Single self-rearming alarm slot. Required architecture pins this
        // to 460100 so it cannot collide with notification IDs (1101-1105,
        // 2101-2105, 3101) and stays distinct from legacy widget slots.
        private const val REQ_BOUNDARY = 460100
        // Legacy slots kept only for cancellation on upgrade. Request code 3 is
        // not listed: it is still live as BackgroundWork's Dart-refresh sender.
        private const val LEGACY_REQ_ALARM = 2
        private const val LEGACY_REQ_BOUNDARY_PRE_460100 = 10
        private const val LEGACY_REQ_JAMAAT_BOUNDARY = 11
        private const val LEGACY_REQ_JAMAAT_OVER = 12
        private const val LEGACY_REQ_MIDNIGHT = 13
        private const val LEGACY_REQ_PRAYER_EXPIRE_TICK = 14
        private const val LEGACY_REQ_JAMAAT_EXPIRE_TICK = 15

        private const val HOME_WIDGET_BACKGROUND_ACTION =
            "es.antonborri.home_widget.action.BACKGROUND"
        private const val HOME_WIDGET_BACKGROUND_RECEIVER =
            "es.antonborri.home_widget.HomeWidgetBackgroundReceiver"
        private const val BOUNDARY_URI = "homewidget://boundary"

        private const val PREFS_NAME = "HomeWidgetPreferences"
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            val storedRaw = readRawSchedule(prefs)
            var raw = storedRaw
            val todayMidnight = WidgetState.localMidnightEpoch(now)

            val rolledOver = WidgetState.isNewLocalDay(storedRaw.computeDay, todayMidnight)
            if (rolledOver) {
                Log.i(
                    TAG,
                    "JT_WIDGET rollover_refresh requested " +
                        "lastComputeDay=${storedRaw.computeDay} todayMidnight=$todayMidnight"
                )
                triggerDartRefresh(context)
                val promoted = WidgetState.promoteNextDayIfAvailable(storedRaw, todayMidnight)
                if (promoted != null) {
                    raw = promoted
                    Log.i(
                        TAG,
                        "JT_WIDGET promoted_next_day computeDay=${promoted.computeDay} " +
                            "fajr=${promoted.today["Fajr"] ?: 0L}"
                    )
                } else {
                    Log.i(TAG, "JT_WIDGET promoted_next_day unavailable")
                }
            }

            val state = WidgetState.compute(now, raw)
            // Read from `raw` (not prefs) so a rollover-promoted date is rendered.
            val islamicDate = raw.islamicDate
            val location = prefs.getString("location", "-") ?: "-"
            val rowLabels = WidgetState.rowLabels(now, raw)
            val rowTimes = WidgetState.rowTimes(now, raw)

            for (id in appWidgetIds) {
                val views = RemoteViews(context.packageName, R.layout.prayer_widget)
                views.setTextViewText(R.id.prayer_name, state.prayerName)
                views.setTextViewText(R.id.prayer_time, state.prayerTimeLabel)
                views.setTextViewText(R.id.remaining_label, state.remainingLabel)
                views.setTextViewText(R.id.jamaat_label, state.jamaatLabel)

                if (state.countdownEpoch > now) {
                    val base = SystemClock.elapsedRealtime() + (state.countdownEpoch - now)
                    views.setChronometerCountDown(R.id.remaining_time, true)
                    views.setChronometer(R.id.remaining_time, base, null, true)
                } else {
                    views.setChronometer(R.id.remaining_time, 0L, null, false)
                    views.setTextViewText(R.id.remaining_time, "-")
                }

                if (state.jamaatCountdownEpoch > now) {
                    views.setViewVisibility(R.id.jamaat_label, View.VISIBLE)
                    views.setViewVisibility(R.id.jamaat_time, View.VISIBLE)
                    val base = SystemClock.elapsedRealtime() +
                        (state.jamaatCountdownEpoch - now)
                    views.setChronometerCountDown(R.id.jamaat_time, true)
                    views.setChronometer(R.id.jamaat_time, base, null, true)
                } else if (state.jamaatTextUsesTimeStyle) {
                    views.setViewVisibility(R.id.jamaat_label, View.VISIBLE)
                    views.setViewVisibility(R.id.jamaat_time, View.VISIBLE)
                    views.setChronometer(R.id.jamaat_time, 0L, null, false)
                    val text = if (state.jamaatValueText.isNotEmpty()) {
                        state.jamaatValueText
                    } else {
                        state.jamaatLabel
                    }
                    views.setTextViewText(R.id.jamaat_time, text)
                } else {
                    views.setViewVisibility(R.id.jamaat_label, View.VISIBLE)
                    views.setViewVisibility(R.id.jamaat_time, View.GONE)
                    views.setChronometer(R.id.jamaat_time, 0L, null, false)
                    views.setTextViewText(R.id.jamaat_time, "-")
                }

                views.setTextViewText(R.id.row_label_1, rowLabels[0])
                views.setTextViewText(R.id.row_time_1, rowTimes[0])
                views.setTextViewText(R.id.row_label_2, rowLabels[1])
                views.setTextViewText(R.id.row_time_2, rowTimes[1])
                views.setTextViewText(R.id.row_label_3, rowLabels[2])
                views.setTextViewText(R.id.row_time_3, rowTimes[2])
                views.setTextViewText(R.id.row_label_4, rowLabels[3])
                views.setTextViewText(R.id.row_time_4, rowTimes[3])
                views.setTextViewText(R.id.islamic_date, islamicDate)
                views.setTextViewText(R.id.location, location)

                // Apply capped widget-only text sizing so the system font scale
                // can never grow widget text past the layout's headroom. See
                // setTextSizeCapped() for the formula.
                views.setTextSizeCapped(context, R.id.prayer_name, 24f)
                views.setTextSizeCapped(context, R.id.prayer_time, 16f)
                views.setTextSizeCapped(context, R.id.remaining_label, 13f)
                views.setTextSizeCapped(context, R.id.remaining_time, 26f)
                views.setTextSizeCapped(context, R.id.jamaat_label, 12f)
                views.setTextSizeCapped(context, R.id.jamaat_time, 22f)
                views.setTextSizeCapped(context, R.id.row_label_1, 13f)
                views.setTextSizeCapped(context, R.id.row_time_1, 14f)
                views.setTextSizeCapped(context, R.id.row_label_2, 13f)
                views.setTextSizeCapped(context, R.id.row_time_2, 14f)
                views.setTextSizeCapped(context, R.id.row_label_3, 13f)
                views.setTextSizeCapped(context, R.id.row_time_3, 14f)
                views.setTextSizeCapped(context, R.id.row_label_4, 13f)
                views.setTextSizeCapped(context, R.id.row_time_4, 14f)
                views.setTextSizeCapped(context, R.id.islamic_date, 13f)
                views.setTextSizeCapped(context, R.id.location, 13f)

                // Ambient glow band: snaps to the slot of the currently-active period.
                renderGlowBand(views, now, raw)

                val launchIntent = context.packageManager
                    .getLaunchIntentForPackage(context.packageName)
                if (launchIntent != null) {
                    val pi = PendingIntent.getActivity(
                        context,
                        0,
                        launchIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                    views.setOnClickPendingIntent(R.id.widget_root, pi)
                }

                appWidgetManager.updateAppWidget(id, views)
            }

            val nextMidnight = WidgetState.nextLocalMidnightEpoch(now)
            val nextBoundary = WidgetState.nextBoundaryEpoch(now, raw, nextMidnight)
            Log.i(
                TAG,
                "JT_WIDGET recalculated now=$now nextBoundary=$nextBoundary " +
                    "countdownEpoch=${state.countdownEpoch}"
            )
            scheduleBoundaryAlarm(context, nextBoundary + 1000L)

            logd(
                "render now=$now currentPeriod=${raw.todayCurrentPeriod(now)} " +
                    "nextBoundary=$nextBoundary countdownEpoch=${state.countdownEpoch} " +
                    "jamaatState=${jamaatStateLabel(state)}"
            )
        } catch (t: Throwable) {
            Log.e(TAG, "Error updating widget", t)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        when (action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                logd("system broadcast: $action")
                cancelLegacyAlarms(context)
                // A reboot clears every AlarmManager entry, and an app update
                // can land on a device whose widget was placed long ago, so
                // onEnabled will never fire again. Re-establish both here.
                BackgroundWork.ensureScheduled(context)
                // Immediate full re-arm: the vibration alarms just got wiped
                // and only the owned RearmWorker engine can restore them —
                // waiting up to 12h for the periodic chain is too long.
                BackgroundWork.runRearmNow(context)
                triggerDartRefresh(context)
                updateAllWidgets(context)
            }
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED -> {
                logd("clock/zone broadcast: $action")
                triggerDartRefresh(context)
                updateAllWidgets(context)
            }
            ACTION_BOUNDARY_TICK -> {
                Log.i(TAG, "JT_WIDGET fired")
                logd("BOUNDARY_TICK received")
                updateAllWidgets(context)
            }
        }
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        logd("widget enabled")
        BackgroundWork.ensureScheduled(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        cancelBoundaryAlarm(context)
        cancelLegacyAlarms(context)
        // Only the widget repaint work stops with the last widget; the daily
        // re-arm keeps running because notifications outlive the widget.
        WorkManager.getInstance(context)
            .cancelUniqueWork(BackgroundWork.WIDGET_MAINTENANCE_WORK)
        logd("widget disabled")
    }

    // ------------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------------

    private fun updateAllWidgets(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        val ids = mgr.getAppWidgetIds(ComponentName(context, PrayerWidgetProvider::class.java))
        if (ids != null && ids.isNotEmpty()) {
            onUpdate(context, mgr, ids)
        }
    }

    private fun readRawSchedule(prefs: SharedPreferences): RawSchedule {
        val today = mapOf(
            "Fajr" to readEpoch(prefs, "epoch_fajr_today"),
            "Sunrise" to readEpoch(prefs, "epoch_sunrise_today"),
            "Dhuhr" to readEpoch(prefs, "epoch_dhuhr_today"),
            "Asr" to readEpoch(prefs, "epoch_asr_today"),
            "Maghrib" to readEpoch(prefs, "epoch_maghrib_today"),
            "Isha" to readEpoch(prefs, "epoch_isha_today"),
        )
        val tomorrow = mapOf(
            "Fajr" to readEpoch(prefs, "epoch_fajr_tomorrow"),
            "Sunrise" to readEpoch(prefs, "epoch_sunrise_tomorrow"),
            "Dhuhr" to readEpoch(prefs, "epoch_dhuhr_tomorrow"),
            "Asr" to readEpoch(prefs, "epoch_asr_tomorrow"),
            "Maghrib" to readEpoch(prefs, "epoch_maghrib_tomorrow"),
            "Isha" to readEpoch(prefs, "epoch_isha_tomorrow"),
        )
        val jamaat = mapOf(
            "Fajr" to readEpoch(prefs, "jamaat_epoch_fajr_today"),
            "Dhuhr" to readEpoch(prefs, "jamaat_epoch_dhuhr_today"),
            "Asr" to readEpoch(prefs, "jamaat_epoch_asr_today"),
            "Maghrib" to readEpoch(prefs, "jamaat_epoch_maghrib_today"),
            "Isha" to readEpoch(prefs, "jamaat_epoch_isha_today"),
        )
        val jamaatTomorrow = mapOf(
            "Fajr" to readEpoch(prefs, "jamaat_epoch_fajr_tomorrow"),
            "Dhuhr" to readEpoch(prefs, "jamaat_epoch_dhuhr_tomorrow"),
            "Asr" to readEpoch(prefs, "jamaat_epoch_asr_tomorrow"),
            "Maghrib" to readEpoch(prefs, "jamaat_epoch_maghrib_tomorrow"),
            "Isha" to readEpoch(prefs, "jamaat_epoch_isha_tomorrow"),
        )
        val localeCode = prefs.getString("locale_code", "en") ?: "en"
        val pattern = prefs.getString("time_format_pattern", "HH:mm") ?: "HH:mm"
        val loc = Localization(
            prayerName = mapOf(
                "Fajr" to (prefs.getString("loc_prayer_fajr", "Fajr") ?: "Fajr"),
                "Sunrise" to (prefs.getString("loc_prayer_sunrise", "Sunrise") ?: "Sunrise"),
                "Dhuhr" to (prefs.getString("loc_prayer_dhuhr", "Dhuhr") ?: "Dhuhr"),
                "Asr" to (prefs.getString("loc_prayer_asr", "Asr") ?: "Asr"),
                "Maghrib" to (prefs.getString("loc_prayer_maghrib", "Maghrib") ?: "Maghrib"),
                "Isha" to (prefs.getString("loc_prayer_isha", "Isha") ?: "Isha"),
            ),
            jamaatInSuffix = prefs.getString("loc_jamaat_in_suffix", "Jamaat in") ?: "Jamaat in",
            jamaatOngoing = prefs.getString("loc_jamaat_ongoing", "Jamaat ongoing") ?: "Jamaat ongoing",
            jamaatOver = prefs.getString("loc_jamaat_over", "Jamaat ended") ?: "Jamaat ended",
            jamaatNa = prefs.getString("loc_jamaat_na", "Jamaat N/A") ?: "Jamaat N/A",
            prayerEndsIn = prefs.getString("loc_prayer_ends_in", "Prayer ends in") ?: "Prayer ends in",
            nextPrayerInTemplate = prefs.getString("loc_next_prayer_in_template", "{0} in") ?: "{0} in",
            nextPrayerJamaatTemplate = prefs.getString(
                "loc_next_prayer_jamaat_template",
                "{0} Jamaat at {1}",
            ) ?: "{0} Jamaat at {1}",
            localeCode = localeCode,
        )
        return RawSchedule(
            today = today,
            fajrTomorrow = readEpoch(prefs, "epoch_fajr_tomorrow"),
            jamaatToday = jamaat,
            computeDay = readEpoch(prefs, "last_compute_day_epoch"),
            locale = loc,
            timeFormatPattern = pattern,
            tomorrow = tomorrow,
            jamaatTomorrow = jamaatTomorrow,
            nextComputeDay = readEpoch(prefs, "next_compute_day_epoch"),
            fajrDayAfterTomorrow = readEpoch(prefs, "epoch_fajr_day_after_tomorrow"),
            islamicDate = prefs.getString("islamic_date", "-") ?: "-",
            islamicDateTomorrow = prefs.getString("islamic_date_tomorrow", "-") ?: "-",
            horizon = readHorizon(prefs),
        )
    }

    /// Reads the rolling multi-day ring. Keys are written by
    /// `WidgetService._horizonRingEntries` — keep the two in sync.
    private fun readHorizon(prefs: SharedPreferences): List<HorizonDay> {
        val count = readEpoch(prefs, "horizon_day_count").toInt()
        if (count <= 0) return emptyList()
        return (0 until count).mapNotNull { day ->
            val midnight = readEpoch(prefs, "day_${day}_midnight")
            if (midnight <= 0L) return@mapNotNull null
            HorizonDay(
                midnight = midnight,
                periods = mapOf(
                    "Fajr" to readEpoch(prefs, "day_${day}_epoch_fajr"),
                    "Sunrise" to readEpoch(prefs, "day_${day}_epoch_sunrise"),
                    "Dhuhr" to readEpoch(prefs, "day_${day}_epoch_dhuhr"),
                    "Asr" to readEpoch(prefs, "day_${day}_epoch_asr"),
                    "Maghrib" to readEpoch(prefs, "day_${day}_epoch_maghrib"),
                    "Isha" to readEpoch(prefs, "day_${day}_epoch_isha"),
                ),
                jamaat = mapOf(
                    "Fajr" to readEpoch(prefs, "day_${day}_jamaat_fajr"),
                    "Dhuhr" to readEpoch(prefs, "day_${day}_jamaat_dhuhr"),
                    "Asr" to readEpoch(prefs, "day_${day}_jamaat_asr"),
                    "Maghrib" to readEpoch(prefs, "day_${day}_jamaat_maghrib"),
                    "Isha" to readEpoch(prefs, "day_${day}_jamaat_isha"),
                ),
                islamicDate = prefs.getString("day_${day}_islamic_date", "-") ?: "-",
            )
        }
    }

    private fun readEpoch(prefs: SharedPreferences, key: String): Long {
        val raw = prefs.all[key] ?: return 0L
        return when (raw) {
            is Long -> raw
            is Int -> raw.toLong()
            is String -> raw.toLongOrNull() ?: 0L
            else -> 0L
        }
    }

    private fun buildBoundaryIntent(ctx: Context, requestCode: Int): PendingIntent {
        val intent = Intent(ctx, PrayerWidgetProvider::class.java)
            .setAction(ACTION_BOUNDARY_TICK)
        return PendingIntent.getBroadcast(
            ctx,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun scheduleBoundaryAlarm(ctx: Context, fireAt: Long) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pi = buildBoundaryIntent(ctx, REQ_BOUNDARY)
        val nowMs = System.currentTimeMillis()
        val deltaSec = ((fireAt - nowMs).coerceAtLeast(0L)) / 1000L
        val canExact =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
        val mode = try {
            if (canExact) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pi)
                "exact"
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pi)
                "inexact"
            }
        } catch (se: SecurityException) {
            // Permission revoked between check and set; fall back without crashing.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAt, pi)
            "inexact_fallback"
        }
        Log.i(TAG, "JT_WIDGET scheduled fireAt=$fireAt deltaSec=$deltaSec mode=$mode req=$REQ_BOUNDARY")
    }

    private fun cancelBoundaryAlarm(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        am.cancel(buildBoundaryIntent(ctx, REQ_BOUNDARY))
    }

    private fun cancelLegacyAlarms(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        // Cancel multi-alarm-scheme PIs from the prior build.
        am.cancel(buildBoundaryIntent(ctx, LEGACY_REQ_BOUNDARY_PRE_460100))
        am.cancel(buildBoundaryIntent(ctx, LEGACY_REQ_JAMAAT_BOUNDARY))
        am.cancel(buildBoundaryIntent(ctx, LEGACY_REQ_JAMAAT_OVER))
        am.cancel(buildBoundaryIntent(ctx, LEGACY_REQ_MIDNIGHT))
        am.cancel(buildBoundaryIntent(ctx, LEGACY_REQ_PRAYER_EXPIRE_TICK))
        am.cancel(buildBoundaryIntent(ctx, LEGACY_REQ_JAMAAT_EXPIRE_TICK))
        // Cancel the very-old home_widget BACKGROUND PI used at request code 2.
        val legacyHwIntent = Intent(HOME_WIDGET_BACKGROUND_ACTION)
            .setComponent(ComponentName(ctx, HOME_WIDGET_BACKGROUND_RECEIVER))
            .setData(Uri.parse(BOUNDARY_URI))
        am.cancel(
            PendingIntent.getBroadcast(
                ctx,
                LEGACY_REQ_ALARM,
                legacyHwIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        )
    }

    private fun triggerDartRefresh(ctx: Context) = BackgroundWork.triggerDartRefresh(ctx)

    /**
     * Renders the ambient glow band into [R.id.glow_band]. The band aligns
     * horizontally with the four bottom-row slots (Fajr, Dhuhr, Asr, Maghrib,
     * Isha minus the currentMain), and the glow snaps to a position that
     * reflects where the currently-active period sits *between* them in time:
     *
     * - Current period before all visible slots → glow at far-left edge
     *   (covers Fajr-current and Sunrise-current cases).
     * - Current period after all visible slots → glow at far-right edge
     *   (covers Isha-current and overnight/pre-Fajr).
     * - Otherwise → midpoint between the two visible slots whose epochs
     *   bracket the current period's epoch (e.g. Dhuhr-current → between
     *   Fajr and Asr slots).
     */
    private fun renderGlowBand(views: RemoteViews, now: Long, raw: RawSchedule) {
        val mainOrder = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
        val periodOrder = listOf("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha")

        var currentPeriod = "Isha"
        for (name in periodOrder) {
            val e = raw.today[name] ?: 0L
            if (e in 1L..now) currentPeriod = name
        }
        var currentMain = "Isha"
        for (name in mainOrder) {
            val e = raw.today[name] ?: 0L
            if (e in 1L..now) currentMain = name
        }

        val currentEpoch = raw.today[currentPeriod] ?: 0L
        val visibleKeys = mainOrder.filter { it != currentMain }.take(4)

        val w = 600
        val h = 40
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        // Slot centers in the bitmap, matching the 4-equal-weight LinearLayout
        // slots in Row 2 of prayer_widget.xml. The 2dp inter-slot margins are
        // negligible at this resolution.
        val slotCenters = floatArrayOf(0.125f * w, 0.375f * w, 0.625f * w, 0.875f * w)
        val edgeMargin = 0.04f * w

        var beforeIdx = -1
        var afterIdx = -1
        if (currentEpoch > 0L) {
            for ((i, key) in visibleKeys.withIndex()) {
                val e = raw.today[key] ?: 0L
                if (e in 1L until currentEpoch) beforeIdx = i
            }
            for ((i, key) in visibleKeys.withIndex()) {
                val e = raw.today[key] ?: 0L
                if (e > currentEpoch) {
                    afterIdx = i
                    break
                }
            }
        }

        val cx: Float = when {
            beforeIdx == -1 && afterIdx >= 0 -> edgeMargin
            afterIdx == -1 && beforeIdx >= 0 -> w - edgeMargin
            beforeIdx >= 0 && afterIdx >= 0 ->
                (slotCenters[beforeIdx] + slotCenters[afterIdx]) / 2f
            else -> w / 2f
        }
        val cy = h / 2f
        val accent = 0xFF26A69A.toInt()

        // Glow oval — radial gradient with soft blur, alphas 0.45 / 0.18 / 0.0.
        val glowHalfW = 170f / 2f
        val glowHalfH = 28f / 2f
        val glowRect = RectF(cx - glowHalfW, cy - glowHalfH, cx + glowHalfW, cy + glowHalfH)
        val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        glowPaint.shader = RadialGradient(
            cx,
            cy,
            maxOf(glowHalfW, glowHalfH),
            intArrayOf(
                accentWithAlpha(accent, 0.45f),
                accentWithAlpha(accent, 0.18f),
                accentWithAlpha(accent, 0.0f),
            ),
            floatArrayOf(0.0f, 0.30f, 0.65f),
            Shader.TileMode.CLAMP,
        )
        glowPaint.maskFilter = BlurMaskFilter(6f, BlurMaskFilter.Blur.NORMAL)
        canvas.drawOval(glowRect, glowPaint)

        // Streak — thin horizontal line with linear gradient fading at both ends.
        val streakHalfW = 170f / 2f
        val streakHalfH = 1f
        val streakRect = RectF(cx - streakHalfW, cy - streakHalfH, cx + streakHalfW, cy + streakHalfH)
        val streakPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        streakPaint.shader = LinearGradient(
            cx - streakHalfW,
            cy,
            cx + streakHalfW,
            cy,
            intArrayOf(
                accentWithAlpha(accent, 0.0f),
                accentWithAlpha(accent, 0.9f),
                accentWithAlpha(accent, 0.0f),
            ),
            floatArrayOf(0.0f, 0.5f, 1.0f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawRect(streakRect, streakPaint)

        views.setImageViewBitmap(R.id.glow_band, bitmap)
    }

    private fun accentWithAlpha(argb: Int, alpha: Float): Int {
        val a = (alpha.coerceIn(0f, 1f) * 255f).toInt() and 0xFF
        return (a shl 24) or (argb and 0x00FFFFFF)
    }

    private fun jamaatStateLabel(state: RenderState): String = when {
        state.jamaatCountdownEpoch > 0L -> "countdown"
        state.jamaatTextUsesTimeStyle -> "ongoing|over"
        state.jamaatLabel.isEmpty() -> "na"
        else -> "static"
    }

    private fun RawSchedule.todayCurrentPeriod(now: Long): String {
        var current = "Isha"
        for (name in listOf("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha")) {
            val e = today[name] ?: 0L
            if (e in 1L..now) current = name
        }
        return current
    }

    private fun logd(message: String) {
        if (Log.isLoggable(TAG, Log.DEBUG)) Log.d(TAG, message)
    }
}

// Applies a widget-only text size derived from a base sp design value, capping
// the system font scale at maxScale so accessibility scaling can never grow
// widget text past the layout's headroom. fontScale < 1.0 is honored (smaller
// system fonts still shrink widget text proportionally); only the oversized
// side is clamped. Uses COMPLEX_UNIT_PX to bypass the launcher's automatic sp
// scaling, making Kotlin the single source of truth.
private fun RemoteViews.setTextSizeCapped(
    context: Context,
    viewId: Int,
    baseSp: Float,
    maxScale: Float = 1.15f,
) {
    val effectiveScale = context.resources.configuration.fontScale.coerceAtMost(maxScale)
    val density = context.resources.displayMetrics.density
    val px = baseSp * density * effectiveScale
    this.setTextViewTextSize(viewId, TypedValue.COMPLEX_UNIT_PX, px)
}

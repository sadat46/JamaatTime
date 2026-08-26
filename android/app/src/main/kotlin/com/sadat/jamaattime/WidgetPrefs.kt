package com.sadat.jamaattime

import android.content.Context
import android.content.SharedPreferences

/// Reads and writes the widget payload that Dart publishes from
/// `WidgetService.updateWidgetData`.
///
/// Kept out of [WidgetState] on purpose: that file is pure JVM so WidgetStateTest
/// can stay plain JUnit with no Robolectric.
object WidgetPrefs {

    const val PREFS_NAME = "HomeWidgetPreferences"

    private val PERIOD_KEYS = listOf("fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha")
    private val JAMAAT_KEYS = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")

    fun of(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun keyToName(key: String): String = key.replaceFirstChar { it.uppercase() }

    fun readRawSchedule(prefs: SharedPreferences): RawSchedule {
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
    /// `WidgetService._ringPayload` — keep the two in sync.
    fun readHorizon(prefs: SharedPreferences): List<HorizonDay> {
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

    fun readEpoch(prefs: SharedPreferences, key: String): Long {
        val raw = prefs.all[key] ?: return 0L
        return when (raw) {
            is Long -> raw
            is Int -> raw.toLong()
            is String -> raw.toLongOrNull() ?: 0L
            else -> 0L
        }
    }

    /// Persists a day promoted from the ring so the pointer advances without
    /// Dart ever running.
    ///
    /// Without this the promotion was recomputed in memory on every render, so
    /// `last_compute_day_epoch` stayed on the last day Dart wrote and every
    /// boundary tick re-ran the rollover branch — including its Dart-refresh
    /// request — for the rest of the day.
    ///
    /// Every key is written unconditionally, zeros included: on the last ring
    /// day there is no tomorrow, and leaving the previous values in place would
    /// resurrect them as "tomorrow".
    fun writePromotedDay(prefs: SharedPreferences, promoted: RawSchedule) {
        val editor = prefs.edit()
        editor.putLong("last_compute_day_epoch", promoted.computeDay)
        editor.putLong("next_compute_day_epoch", promoted.nextComputeDay)
        editor.putLong("epoch_fajr_day_after_tomorrow", promoted.fajrDayAfterTomorrow)
        for (key in PERIOD_KEYS) {
            val name = keyToName(key)
            editor.putLong("epoch_${key}_today", promoted.today[name] ?: 0L)
            editor.putLong("epoch_${key}_tomorrow", promoted.tomorrow[name] ?: 0L)
        }
        for (key in JAMAAT_KEYS) {
            val name = keyToName(key)
            editor.putLong("jamaat_epoch_${key}_today", promoted.jamaatToday[name] ?: 0L)
            editor.putLong("jamaat_epoch_${key}_tomorrow", promoted.jamaatTomorrow[name] ?: 0L)
        }
        editor.putString("islamic_date", promoted.islamicDate)
        editor.putString("islamic_date_tomorrow", promoted.islamicDateTomorrow)
        // commit, not apply: the process hosting a broadcast receiver can be
        // torn down as soon as onReceive returns.
        editor.commit()
    }
}

package com.sadat.jamaattime

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

private val PERIOD_ORDER = listOf("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha")
private val MAIN_PRAYER_ORDER = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
private const val JAMAAT_ONGOING_WINDOW_MS = 10L * 60 * 1000

data class RawSchedule(
    val today: Map<String, Long>,
    val fajrTomorrow: Long,
    val jamaatToday: Map<String, Long>,
    val computeDay: Long,
    val locale: Localization,
    val timeFormatPattern: String,
    val tomorrow: Map<String, Long> = emptyMap(),
    val jamaatTomorrow: Map<String, Long> = emptyMap(),
    val nextComputeDay: Long = 0L,
    val fajrDayAfterTomorrow: Long = 0L,
    val islamicDate: String = "-",
    val islamicDateTomorrow: String = "-",
    /// Rolling multi-day payload, ascending by date. Empty when the widget data
    /// was written by a build predating the ring.
    val horizon: List<HorizonDay> = emptyList(),
)

/// One day of the rolling horizon ring written by WidgetService.
data class HorizonDay(
    val midnight: Long,
    val periods: Map<String, Long>,
    val jamaat: Map<String, Long>,
    val islamicDate: String,
)

data class Localization(
    val prayerName: Map<String, String>,
    val jamaatInSuffix: String,
    val jamaatOngoing: String,
    val jamaatOver: String,
    val jamaatNa: String,
    val prayerEndsIn: String,
    val nextPrayerInTemplate: String,
    val nextPrayerJamaatTemplate: String,
    val localeCode: String,
)

data class RenderState(
    val prayerName: String,
    val prayerTimeLabel: String,
    val remainingLabel: String,
    val countdownEpoch: Long,
    val jamaatLabel: String,
    val jamaatValueText: String,
    val jamaatCountdownEpoch: Long,
    val jamaatTextUsesTimeStyle: Boolean,
)

object WidgetState {

    fun compute(now: Long, raw: RawSchedule): RenderState {
        val currentPeriod = currentPeriod(now, raw.today)
        val currentMainPrayer = currentMainPrayer(now, raw.today)
        val nextPeriod = nextPeriod(now, raw.today)

        val nextPeriodEpoch = nextPeriod?.let { raw.today[it] ?: 0L } ?: 0L
        val effectiveNextEpoch =
            if (nextPeriodEpoch > now) nextPeriodEpoch else raw.fajrTomorrow

        val prayerName = raw.locale.prayerName[currentPeriod] ?: currentPeriod
        val currentEpoch = raw.today[currentPeriod] ?: 0L
        val prayerTimeLabel = if (currentEpoch > 0L) {
            formatHm(currentEpoch, raw.timeFormatPattern, raw.locale.localeCode)
        } else {
            "-"
        }

        val countdownEpoch = if (effectiveNextEpoch > now) effectiveNextEpoch else 0L

        val isSunrise = currentPeriod == "Sunrise"
        val remainingLabel = if (isSunrise) {
            val sunriseNext = if (nextPeriod != null && MAIN_PRAYER_ORDER.contains(nextPeriod)) {
                nextPeriod
            } else {
                "Dhuhr"
            }
            val nextName = raw.locale.prayerName[sunriseNext] ?: sunriseNext
            raw.locale.nextPrayerInTemplate.replace("{0}", nextName)
        } else {
            raw.locale.prayerEndsIn
        }

        val jamaat = computeJamaat(
            now = now,
            raw = raw,
            currentPeriod = currentPeriod,
            currentMainPrayer = currentMainPrayer,
            nextPeriod = nextPeriod,
        )

        return RenderState(
            prayerName = prayerName,
            prayerTimeLabel = prayerTimeLabel,
            remainingLabel = remainingLabel,
            countdownEpoch = countdownEpoch,
            jamaatLabel = jamaat.label,
            jamaatValueText = jamaat.valueText,
            jamaatCountdownEpoch = jamaat.countdownEpoch,
            jamaatTextUsesTimeStyle = jamaat.textUsesTimeStyle,
        )
    }

    /// How soon to repaint when the stored payload can no longer describe today.
    /// Short enough that the widget recovers the same day a refresh lands,
    /// long enough not to spin on a device that is throttling everything.
    const val STALE_RETRY_MS = 60L * 60 * 1000

    fun nextBoundaryEpoch(now: Long, raw: RawSchedule, nextLocalMidnight: Long): Long {
        val candidates = mutableListOf<Long>()
        var anyTodayFuture = false
        for (name in PERIOD_ORDER) {
            val e = raw.today[name] ?: 0L
            if (e > now) {
                candidates += e
                anyTodayFuture = true
            }
        }
        if (!anyTodayFuture && raw.fajrTomorrow > now) {
            candidates += raw.fajrTomorrow
        }
        for (name in MAIN_PRAYER_ORDER) {
            val j = raw.jamaatToday[name] ?: 0L
            if (j > 0L) {
                if (j > now) candidates += j
                val over = j + JAMAAT_ONGOING_WINDOW_MS
                if (over > now) candidates += over
            }
        }

        // Nothing in the payload is still ahead of us, so the ring could not
        // cover today. Scheduling midnight alone here is what made an expired
        // widget repaint the same stale data once a day forever: the tick woke,
        // found the same dead payload, and re-armed for the next midnight.
        if (candidates.isEmpty()) {
            return minOf(nextLocalMidnight, now + STALE_RETRY_MS)
                .coerceAtLeast(now + 60_000L)
        }

        if (nextLocalMidnight > now) candidates += nextLocalMidnight
        return candidates.min()
    }

    /// True when the stored payload can no longer describe [todayMidnight] —
    /// the ring ran out, was never written, or the clock jumped backwards.
    ///
    /// Evaluate *after* promoteNextDayIfAvailable has had its chance, so a
    /// mismatch means the ring genuinely could not supply today.
    fun isPayloadStale(now: Long, raw: RawSchedule, todayMidnight: Long): Boolean =
        raw.computeDay != todayMidnight ||
            (PERIOD_ORDER.none { (raw.today[it] ?: 0L) > now } && raw.fajrTomorrow <= now)

    /// Rolls [raw] forward to [todayMidnight] using the multi-day ring written
    /// by WidgetService, falling back to the old single-day promotion.
    ///
    /// The ring is what keeps the widget alive when no Dart refresh has run for
    /// days: the previous scheme could only promote tomorrow→today once and
    /// then froze on stale data forever. Returns null when no stored day matches
    /// today, which is the genuine "we are out of data" case.
    fun promoteNextDayIfAvailable(raw: RawSchedule, todayMidnight: Long): RawSchedule? {
        if (!isNewLocalDay(raw.computeDay, todayMidnight)) return null

        selectDayForMidnight(raw, todayMidnight)?.let { return it }

        // Pre-ring payload (widget data written by an older build).
        if (raw.nextComputeDay != todayMidnight) return null
        if (!hasCompletePeriodPayload(raw.tomorrow)) return null
        return raw.copy(
            today = raw.tomorrow,
            fajrTomorrow = raw.fajrDayAfterTomorrow,
            jamaatToday = raw.jamaatTomorrow,
            computeDay = raw.nextComputeDay,
            islamicDate = raw.islamicDateTomorrow,
        )
    }

    /// Finds the ring entry whose midnight equals [todayMidnight] and rebuilds
    /// the schedule around it.
    ///
    /// The following day feeds the cross-midnight "next prayer" countdown, but
    /// only when it is present *and* actually the next calendar day: readHorizon
    /// drops unparseable entries, which compacts the list, so `index + 1` is not
    /// necessarily contiguous. On the ring's last day — or across a gap — the day
    /// still renders, just without a tomorrow-Fajr countdown. A correct day with
    /// no countdown beats promoting a wrong one, and it buys a full extra day of
    /// headroom before the ring is genuinely exhausted.
    fun selectDayForMidnight(raw: RawSchedule, todayMidnight: Long): RawSchedule? {
        val ring = raw.horizon
        if (ring.isEmpty()) return null

        val index = ring.indexOfFirst { it.midnight == todayMidnight }
        if (index < 0) return null

        val day = ring[index]
        if (!hasCompletePeriodPayload(day.periods)) return null

        val next = ring.getOrNull(index + 1)
            ?.takeIf { isContiguous(day.midnight, it.midnight) }
        val dayAfter = next?.let { n ->
            ring.getOrNull(index + 2)?.takeIf { isContiguous(n.midnight, it.midnight) }
        }

        return raw.copy(
            today = day.periods,
            fajrTomorrow = next?.periods?.get("Fajr") ?: 0L,
            jamaatToday = day.jamaat,
            computeDay = day.midnight,
            islamicDate = day.islamicDate,
            tomorrow = next?.periods ?: emptyMap(),
            jamaatTomorrow = next?.jamaat ?: emptyMap(),
            // 0 stops the pre-ring fallback in promoteNextDayIfAvailable from
            // firing on a day the ring could not actually supply.
            nextComputeDay = next?.midnight ?: 0L,
            fajrDayAfterTomorrow = dayAfter?.periods?.get("Fajr") ?: 0L,
            islamicDateTomorrow = next?.islamicDate ?: "-",
        )
    }

    /// Ring days are one calendar day apart. The tolerance absorbs a DST shift
    /// without accepting the gap a dropped day leaves behind.
    private fun isContiguous(midnight: Long, nextMidnight: Long): Boolean =
        nextMidnight - midnight in 20L * 3600_000..28L * 3600_000

    fun isNewLocalDay(lastComputeDay: Long, todayMidnight: Long): Boolean =
        lastComputeDay > 0L && todayMidnight != lastComputeDay

    fun rowLabels(now: Long, raw: RawSchedule): List<String> =
        rowPrayerKeys(now, raw.today).map { name ->
            if (name == "-") "-" else raw.locale.prayerName[name] ?: name
        }

    fun rowTimes(now: Long, raw: RawSchedule): List<String> =
        rowPrayerKeys(now, raw.today).map { name ->
            val epoch = raw.today[name] ?: 0L
            if (name == "-" || epoch <= 0L) {
                "-"
            } else {
                formatHm(epoch, raw.timeFormatPattern, raw.locale.localeCode)
            }
        }

    fun formatHm(epoch: Long, pattern: String, localeCode: String): String {
        val fmt = SimpleDateFormat(pattern, Locale.US)
        fmt.timeZone = TimeZone.getDefault()
        val s = fmt.format(Date(epoch))
        return if (localeCode == "bn") toBanglaDigits(s) else s
    }

    fun localMidnightEpoch(epoch: Long, tz: TimeZone = TimeZone.getDefault()): Long {
        val cal = Calendar.getInstance(tz)
        cal.timeInMillis = epoch
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    fun nextLocalMidnightEpoch(epoch: Long, tz: TimeZone = TimeZone.getDefault()): Long {
        val cal = Calendar.getInstance(tz)
        cal.timeInMillis = epoch
        cal.add(Calendar.DAY_OF_MONTH, 1)
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    private data class JamaatSub(
        val label: String,
        val valueText: String,
        val countdownEpoch: Long,
        val textUsesTimeStyle: Boolean,
    )

    private fun computeJamaat(
        now: Long,
        raw: RawSchedule,
        currentPeriod: String,
        currentMainPrayer: String,
        nextPeriod: String?,
    ): JamaatSub {
        if (currentPeriod == "Sunrise") {
            val sunriseNext = if (nextPeriod != null && MAIN_PRAYER_ORDER.contains(nextPeriod)) {
                nextPeriod
            } else {
                "Dhuhr"
            }
            val jamaatEpoch = raw.jamaatToday[sunriseNext] ?: 0L
            if (jamaatEpoch <= 0L) {
                return JamaatSub(raw.locale.jamaatNa, "", 0L, false)
            }
            val prayerLabel = raw.locale.prayerName[sunriseNext] ?: sunriseNext
            val timeLabel = formatHm(jamaatEpoch, raw.timeFormatPattern, raw.locale.localeCode)
            val label = raw.locale.nextPrayerJamaatTemplate
                .replace("{0}", prayerLabel)
                .replace("{1}", timeLabel)
            return JamaatSub(label, "", 0L, false)
        }

        val fajrToday = raw.today["Fajr"] ?: 0L
        val isOvernightIsha = currentPeriod == "Isha" && fajrToday > 0L && now < fajrToday
        if (isOvernightIsha) {
            return overSub(raw)
        }

        val jamaatEpoch = raw.jamaatToday[currentMainPrayer] ?: 0L
        if (jamaatEpoch <= 0L) {
            return JamaatSub(raw.locale.jamaatNa, "", 0L, false)
        }

        if (now < jamaatEpoch) {
            return JamaatSub(
                label = raw.locale.jamaatInSuffix,
                valueText = "",
                countdownEpoch = jamaatEpoch,
                textUsesTimeStyle = false,
            )
        }
        if (now < jamaatEpoch + JAMAAT_ONGOING_WINDOW_MS) {
            return ongoingSub(raw)
        }
        return overSub(raw)
    }

    private fun overSub(raw: RawSchedule): JamaatSub {
        val base = baseLabel(raw.locale.jamaatInSuffix)
        return JamaatSub(
            label = base,
            valueText = statusValue(raw.locale.jamaatOver, base),
            countdownEpoch = 0L,
            textUsesTimeStyle = true,
        )
    }

    private fun ongoingSub(raw: RawSchedule): JamaatSub {
        val base = baseLabel(raw.locale.jamaatInSuffix)
        return JamaatSub(
            label = base,
            valueText = statusValue(raw.locale.jamaatOngoing, base),
            countdownEpoch = 0L,
            textUsesTimeStyle = true,
        )
    }

    private fun baseLabel(seedRaw: String): String {
        val seed = seedRaw.trim()
        val firstSpace = seed.indexOf(' ')
        return if (firstSpace > 0) seed.substring(0, firstSpace).trim() else seed
    }

    private fun statusValue(fullLabelRaw: String, baseLabelRaw: String): String {
        val full = fullLabelRaw.trim()
        val base = baseLabelRaw.trim()
        if (base.isNotEmpty() && full.startsWith(base)) {
            val remainder = full.substring(base.length).trimStart()
            if (remainder.isNotEmpty()) return remainder
        }
        val firstSpace = full.indexOf(' ')
        if (firstSpace > 0 && firstSpace < full.length - 1) {
            return full.substring(firstSpace + 1).trimStart()
        }
        return full
    }

    private fun currentPeriod(now: Long, today: Map<String, Long>): String {
        var current = "Isha"
        for (name in PERIOD_ORDER) {
            val e = today[name] ?: 0L
            if (e > 0L && e <= now) current = name
        }
        return current
    }

    private fun currentMainPrayer(now: Long, today: Map<String, Long>): String {
        var current = "Isha"
        for (name in MAIN_PRAYER_ORDER) {
            val e = today[name] ?: 0L
            if (e > 0L && e <= now) current = name
        }
        return current
    }

    private fun nextPeriod(now: Long, today: Map<String, Long>): String? {
        for (name in PERIOD_ORDER) {
            val e = today[name] ?: 0L
            if (e > now) return name
        }
        return null
    }

    private fun rowPrayerKeys(now: Long, today: Map<String, Long>): List<String> {
        val rows = MAIN_PRAYER_ORDER
            .filter { it != currentMainPrayer(now, today) }
            .take(4)
            .toMutableList()
        while (rows.size < 4) rows += "-"
        return rows
    }

    private fun hasCompletePeriodPayload(schedule: Map<String, Long>): Boolean =
        PERIOD_ORDER.all { (schedule[it] ?: 0L) > 0L }

    private fun toBanglaDigits(s: String): String = buildString(s.length) {
        for (c in s) {
            append(if (c in '0'..'9') ('০'.code + (c - '0')).toChar() else c)
        }
    }
}

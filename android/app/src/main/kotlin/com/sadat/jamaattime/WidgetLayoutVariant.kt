package com.sadat.jamaattime

/** Base sp sizes for one rendering of the prayer widget. */
internal data class WidgetTextSizes(
    val prayerName: Float,
    val prayerTime: Float,
    val remainingLabel: Float,
    val remainingTime: Float,
    val jamaatLabel: Float,
    val jamaatTime: Float,
    val rowLabel: Float,
    val rowTime: Float,
    val footer: Float,
)

/**
 * The widget designs, tallest first.
 *
 * "4x2" is a cell count, not a size: One UI gives it ~241dp of height, MagicOS
 * ~174dp. The prayer-times row is the only flexible row, so a design taller than
 * its cell silently crushes that row to nothing. Each variant therefore declares
 * the height it needs, and the tallest one that fits is shown.
 *
 * [fixedDp] + [textDp] * font scale is an upper bound fitted to on-device
 * measurements with Bangla text, whose lines are taller than English ones.
 * Re-measure when changing a layout or a text size.
 */
internal enum class WidgetLayoutVariant(
    private val fixedDp: Float,
    private val textDp: Float,
    val verticalPaddingDp: Float,
    val maxFontScale: Float,
    val showsGlow: Boolean,
    val showsLocation: Boolean,
    val sizes: WidgetTextSizes,
) {
    FULL(
        fixedDp = 82f,
        textDp = 133f,
        verticalPaddingDp = 12f,
        maxFontScale = 1.15f,
        showsGlow = true,
        showsLocation = true,
        sizes = WidgetTextSizes(24f, 16f, 13f, 26f, 12f, 22f, 13f, 14f, 13f),
    ),

    // Short variants ignore an enlarged system font: there is no height to grow into.
    COMPACT(
        fixedDp = 58f,
        textDp = 113f,
        verticalPaddingDp = 8f,
        maxFontScale = 1f,
        showsGlow = true,
        showsLocation = true,
        sizes = WidgetTextSizes(22f, 15f, 12f, 24f, 12f, 20f, 13f, 14f, 12f),
    ),
    TIGHT(
        fixedDp = 32f,
        textDp = 80f,
        verticalPaddingDp = 4f,
        maxFontScale = 1f,
        showsGlow = false,
        showsLocation = false,
        sizes = WidgetTextSizes(18f, 13f, 11f, 18f, 11f, 14f, 11f, 12f, 11f),
    );

    fun effectiveFontScale(systemFontScale: Float): Float =
        systemFontScale.coerceAtMost(maxFontScale)

    fun neededHeightDp(systemFontScale: Float): Float =
        fixedDp + textDp * effectiveFontScale(systemFontScale)

    companion object {
        /** [heightDp] is 0 when the launcher has not reported a size yet. */
        fun forHeight(heightDp: Int, systemFontScale: Float): WidgetLayoutVariant {
            if (heightDp <= 0) return COMPACT
            return entries.firstOrNull { it.neededHeightDp(systemFontScale) <= heightDp }
                ?: TIGHT
        }
    }
}

package com.sadat.jamaattime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetLayoutVariantTest {

    private val fontScales = listOf(0.85f, 1f, 1.15f, 1.3f, 2f)

    @Test
    fun `A52 4x2 cell keeps the full design`() {
        assertEquals(WidgetLayoutVariant.FULL, WidgetLayoutVariant.forHeight(241, 1.15f))
    }

    @Test
    fun `Honor 4x2 cell gets the compact design at every font size`() {
        for (scale in fontScales.filter { it >= 1f }) {
            assertEquals(WidgetLayoutVariant.COMPACT, WidgetLayoutVariant.forHeight(174, scale))
        }
    }

    @Test
    fun `Honor 4x3 cell gets the full design`() {
        assertEquals(WidgetLayoutVariant.FULL, WidgetLayoutVariant.forHeight(270, 1f))
    }

    @Test
    fun `minimum resize height falls back to the tight design`() {
        assertEquals(WidgetLayoutVariant.TIGHT, WidgetLayoutVariant.forHeight(110, 1f))
    }

    // Tallest heights measured on the Honor and A52, with Bangla text, as (font scale, dp).
    @Test
    fun `budgets cover the measured heights`() {
        fun check(variant: WidgetLayoutVariant, scale: Float, measuredDp: Float) =
            assertTrue("$variant $scale", variant.neededHeightDp(scale) >= measuredDp)
        check(WidgetLayoutVariant.FULL, 1f, 208f)
        check(WidgetLayoutVariant.FULL, 1.15f, 228.3f)
        check(WidgetLayoutVariant.COMPACT, 1f, 168.7f)
        check(WidgetLayoutVariant.COMPACT, 1.15f, 168.7f)
        check(WidgetLayoutVariant.TIGHT, 1f, 111f)
    }

    @Test
    fun `unreported height gets the compact design`() {
        assertEquals(WidgetLayoutVariant.COMPACT, WidgetLayoutVariant.forHeight(0, 1f))
    }

    // Android 12+ hosts pick the largest entry that fits, so the order must hold.
    @Test
    fun `needed heights strictly decrease from full to tight`() {
        for (scale in fontScales) {
            val heights = WidgetLayoutVariant.entries.map { it.neededHeightDp(scale) }
            assertTrue("scale=$scale $heights", heights.zipWithNext().all { (a, b) -> a > b })
        }
    }
}

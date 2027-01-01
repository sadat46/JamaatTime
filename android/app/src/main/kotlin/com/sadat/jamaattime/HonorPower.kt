package com.sadat.jamaattime

import android.os.Build

/** Native twin of `HonorPowerService.isAffectedVendor` on the Dart side. */
object HonorPower {
    private val VENDORS = setOf("honor", "huawei")

    /** True on phones whose power manager holds ordinary exact alarms on battery. */
    val holdsExactAlarms: Boolean
        get() = isAffectedVendor(Build.MANUFACTURER, Build.BRAND)

    fun isAffectedVendor(manufacturer: String?, brand: String?): Boolean =
        manufacturer?.trim()?.lowercase() in VENDORS || brand?.trim()?.lowercase() in VENDORS
}

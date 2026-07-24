package com.sadat.jamaattime.autovibration

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AutoVibrationReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val prayer = intent.getStringExtra(AutoVibrationScheduler.EXTRA_PRAYER) ?: "unknown"

        when (action) {
            AutoVibrationScheduler.ACTION_START -> AutoVibrationRinger.applyStart(context, prayer)
            AutoVibrationScheduler.ACTION_END -> AutoVibrationRinger.applyEnd(context, prayer)
        }
    }
}

package com.sadat.jamaattime.autovibration

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.util.Log

/**
 * Ringer-mode switching for a vibration window, shared by [AutoVibrationReceiver]
 * (the normal alarm path) and [AutoVibrationScheduler] (the inline path taken when
 * a reschedule lands inside a window whose START never ran).
 *
 * The snapshot is what makes END able to restore the user's own ringer mode, so it
 * must be written exactly once per window — see [hasSnapshot].
 */
object AutoVibrationRinger {
    private const val TAG = "AutoVibrationReceiver"
    private const val PREFS = "auto_vibration_state"

    private fun snapshotKey(prayer: String) = "snapshot_${prayer.lowercase()}"

    fun hasSnapshot(context: Context, prayer: String): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getInt(snapshotKey(prayer), -1) >= 0

    fun applyStart(context: Context, prayer: String) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        if (!hasDndAccessIfRequired(context)) {
            Log.w(TAG, "DND access missing; no-op for START prayer=$prayer")
            return
        }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val current = audio.ringerMode
        prefs.edit().putInt(snapshotKey(prayer), current).apply()
        try {
            audio.ringerMode = AudioManager.RINGER_MODE_VIBRATE
            Log.i(TAG, "START prayer=$prayer prev=$current -> VIBRATE")
        } catch (e: SecurityException) {
            Log.w(TAG, "START prayer=$prayer denied: ${e.message}")
        }
    }

    fun applyEnd(context: Context, prayer: String) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        if (!hasDndAccessIfRequired(context)) {
            Log.w(TAG, "DND access missing; no-op for END prayer=$prayer")
            return
        }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val saved = prefs.getInt(snapshotKey(prayer), -1)
        prefs.edit().remove(snapshotKey(prayer)).apply()
        if (saved < 0) {
            Log.i(TAG, "END prayer=$prayer no snapshot; leaving ringer as-is")
            return
        }
        try {
            audio.ringerMode = saved
            Log.i(TAG, "END prayer=$prayer restored=$saved")
        } catch (e: SecurityException) {
            Log.w(TAG, "END prayer=$prayer denied: ${e.message}")
        }
    }

    /**
     * On Android 7+ (N), changing ringer mode TO/FROM SILENT requires DND access.
     * Switching between NORMAL and VIBRATE may also be gated on some OEMs, so we
     * require it across the board on M+.
     */
    private fun hasDndAccessIfRequired(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return false
        return nm.isNotificationPolicyAccessGranted
    }
}

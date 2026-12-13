package com.jimmy.religiousapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat

class AthkarBubbleWakeReceiver : BroadcastReceiver() {
    companion object {
        private const val HOME_WIDGET_PREFS = "HomeWidgetPreferences"
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        const val KEY_PENDING_WAKE_MODE = "pending_fcm_wake_mode"
        const val KEY_PENDING_WAKE_DELAY_MS = "pending_fcm_wake_delay_ms"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val appContext = context.applicationContext
        val homePrefs = appContext.getSharedPreferences(HOME_WIDGET_PREFS, Context.MODE_PRIVATE)
        val mode = homePrefs.getString(KEY_PENDING_WAKE_MODE, null)?.trim()
        if (mode != AthkarAlarmReceiver.MODE_MORNING &&
            mode != AthkarAlarmReceiver.MODE_EVENING &&
            mode != AthkarAlarmReceiver.MODE_SURAH_MULK
        ) {
            return
        }

        val delayMs = (homePrefs.getString(KEY_PENDING_WAKE_DELAY_MS, "5000")?.toLongOrNull()
            ?: 5_000L).coerceIn(0L, 20_000L)
        homePrefs.edit()
            .remove(KEY_PENDING_WAKE_MODE)
            .remove(KEY_PENDING_WAKE_DELAY_MS)
            .apply()

        val flutterPrefs = appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        val nowMs = System.currentTimeMillis()
        val lastMs = try {
            flutterPrefs.getLong("flutter.last_bubble_trigger_${mode}_ms", 0L)
        } catch (_: Exception) {
            0L
        }
        if (lastMs > 0L && (nowMs - lastMs) < 90_000L) {
            return
        }
        flutterPrefs.edit().putLong("flutter.last_bubble_trigger_${mode}_ms", nowMs).apply()

        val canDraw = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(appContext)
        } else {
            true
        }
        if (!canDraw) return

        try {
            val pm = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
            val wakeLock = pm?.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "religiousapp:FcmBubbleWake"
            )
            wakeLock?.acquire(delayMs + 8000L)
        } catch (_: Exception) {}

        flutterPrefs.edit().putString("flutter.active_overlay_mode_v1", mode).apply()

        val serviceIntent = Intent(appContext, AthkarBubbleTriggerService::class.java).apply {
            putExtra(AthkarAlarmReceiver.EXTRA_BUBBLE_MODE, mode)
            putExtra(AthkarAlarmReceiver.EXTRA_IS_MORNING, mode == AthkarAlarmReceiver.MODE_MORNING)
            putExtra(AthkarBubbleTriggerService.EXTRA_DELAY_MS, delayMs)
            putExtra(AthkarBubbleTriggerService.EXTRA_FROM_FCM, true)
        }
        try {
            ContextCompat.startForegroundService(appContext, serviceIntent)
        } catch (_: Exception) {}
    }
}

package com.jimmy.religiousapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper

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
        val delayMs = (homePrefs.getString(KEY_PENDING_WAKE_DELAY_MS, "0")?.toLongOrNull()
            ?: 0L).coerceIn(0L, 20_000L)
        homePrefs.edit()
            .remove(KEY_PENDING_WAKE_MODE)
            .remove(KEY_PENDING_WAKE_DELAY_MS)
            .apply()

        val isFloatingDhikr = mode == FloatingDhikrAlarmReceiver.MODE_DHIKR
        val isDailyAthkarBubble = mode == AthkarAlarmReceiver.MODE_MORNING ||
            mode == AthkarAlarmReceiver.MODE_EVENING ||
            mode == AthkarAlarmReceiver.MODE_SURAH_MULK
        if (!isFloatingDhikr && !isDailyAthkarBubble) {
            return
        }

        val flutterPrefs = appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        if (isFloatingDhikr) {
            if (!NativeAdhanScheduler.onFloatingDhikrFcmTriggered(appContext)) {
                return
            }
        } else {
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
        }

        if (!NativeOverlayController.canDrawOverlays(appContext)) return

        val showAction = {
            if (isFloatingDhikr) {
                NativeOverlayController.showDhikrOverlay(appContext, null)
            } else {
                NativeOverlayController.showAthkarBubble(appContext, mode!!)
            }
        }

        if (delayMs > 0L) {
            Handler(Looper.getMainLooper()).postDelayed({ showAction() }, delayMs)
        } else {
            showAction()
        }
    }
}

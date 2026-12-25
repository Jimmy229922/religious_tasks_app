package com.jimmy.religiousapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AthkarAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val EXTRA_IS_MORNING = "is_morning"
        const val EXTRA_BUBBLE_MODE = "bubble_mode"
        const val MODE_MORNING = "ATHKAR_MORNING"
        const val MODE_EVENING = "ATHKAR_EVENING"
        const val MODE_SURAH_MULK = "SURAH_MULK"
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_ACTIVE_OVERLAY_MODE = "flutter.active_overlay_mode_v1"
        private const val KEY_MORNING_ENABLED = "flutter.morning_athkar_reminder_enabled_v1"
        private const val KEY_EVENING_ENABLED = "flutter.evening_athkar_reminder_enabled_v1"
        private const val KEY_SURAH_MULK_ENABLED = "flutter.surah_mulk_bubble_enabled_v1"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        val explicitMode = intent.getStringExtra(EXTRA_BUBBLE_MODE)
        val isMorningLegacy = intent.getBooleanExtra(EXTRA_IS_MORNING, true)
        val mode = if (!explicitMode.isNullOrBlank()) {
            explicitMode
        } else if (isMorningLegacy) {
            MODE_MORNING
        } else {
            MODE_EVENING
        }

        val reqCode = when (mode) {
            MODE_SURAH_MULK -> NativeAdhanScheduler.SURAH_MULK_REQUEST_CODE
            MODE_EVENING -> NativeAdhanScheduler.ATHKAR_EVENING_REQUEST_CODE
            else -> NativeAdhanScheduler.ATHKAR_MORNING_REQUEST_CODE
        }
        NativeAdhanScheduler.rescheduleNextAthkarDay(appContext, reqCode, mode)

        val flutterPrefs = appContext.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val isEnabled = when (mode) {
            MODE_MORNING -> flutterPrefs.getBoolean(KEY_MORNING_ENABLED, true)
            MODE_EVENING -> flutterPrefs.getBoolean(KEY_EVENING_ENABLED, true)
            MODE_SURAH_MULK -> flutterPrefs.getBoolean(KEY_SURAH_MULK_ENABLED, true)
            else -> false
        }
        if (!isEnabled) {
            return
        }

        val nowMs = System.currentTimeMillis()
        val lastTriggerMs = try {
            flutterPrefs.getLong("flutter.last_bubble_trigger_${mode}_ms", 0L)
        } catch (_: Exception) {
            0L
        }
        if (lastTriggerMs > 0L && (nowMs - lastTriggerMs) < 90_000L) {
            return
        }

        if (!NativeOverlayController.canDrawOverlays(appContext)) {
            if (mode == MODE_MORNING || mode == MODE_EVENING) {
                AthkarFocusGuardService.syncState(appContext)
            }
            return
        }

        flutterPrefs.edit()
            .putLong("flutter.last_bubble_trigger_${mode}_ms", nowMs)
            .putString(KEY_ACTIVE_OVERLAY_MODE, mode)
            .apply()

        NativeOverlayController.showAthkarBubble(appContext, mode)
        if (mode == MODE_MORNING || mode == MODE_EVENING) {
            AthkarFocusGuardService.syncState(appContext)
        }
    }
}

package com.jimmy.religiousapp

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

class AthkarBubbleWakeReceiver : BroadcastReceiver() {
    companion object {
        private const val HOME_WIDGET_PREFS = "HomeWidgetPreferences"
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val WAKE_CHANNEL_ID = "athkar_wake_reminder_v1"
        private const val KEY_MORNING_ENABLED = "flutter.morning_athkar_reminder_enabled_v1"
        private const val KEY_EVENING_ENABLED = "flutter.evening_athkar_reminder_enabled_v1"
        private const val KEY_SURAH_MULK_ENABLED = "flutter.surah_mulk_bubble_enabled_v1"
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
            val isEnabled = when (mode) {
                AthkarAlarmReceiver.MODE_MORNING -> flutterPrefs.getBoolean(KEY_MORNING_ENABLED, true)
                AthkarAlarmReceiver.MODE_EVENING -> flutterPrefs.getBoolean(KEY_EVENING_ENABLED, true)
                AthkarAlarmReceiver.MODE_SURAH_MULK -> flutterPrefs.getBoolean(KEY_SURAH_MULK_ENABLED, true)
                else -> false
            }
            if (!isEnabled) {
                return
            }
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
            showWakeNotification(appContext, mode!!)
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
            val startedService = try {
                val serviceIntent = Intent(appContext, AthkarBubbleTriggerService::class.java).apply {
                    putExtra(AthkarAlarmReceiver.EXTRA_BUBBLE_MODE, mode)
                    putExtra(AthkarBubbleTriggerService.EXTRA_DELAY_MS, delayMs)
                    putExtra(AthkarBubbleTriggerService.EXTRA_FROM_FCM, true)
                }
                ContextCompat.startForegroundService(appContext, serviceIntent)
                true
            } catch (_: Exception) {
                false
            }
            if (!startedService) {
                Handler(Looper.getMainLooper()).postDelayed({ showAction() }, delayMs)
            }
        } else {
            showAction()
        }
    }

    private fun showWakeNotification(context: Context, mode: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    WAKE_CHANNEL_ID,
                    "تذكيرات الأذكار وسورة الملك",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "إشعار تمهيدي قبل ظهور الأيقونة العائمة للأذكار وسورة الملك"
                }
                nm.createNotificationChannel(channel)
            }

            val (notifId, target, title, body) = when (mode) {
                AthkarAlarmReceiver.MODE_SURAH_MULK -> WakeNotifSpec(
                    7123,
                    "surah_mulk",
                    "موعد قراءة سورة الملك 🌙",
                    "المنجية قبل النوم؛ اضغط للقراءة أو انتظر ظهور الأيقونة العائمة."
                )
                AthkarAlarmReceiver.MODE_EVENING -> WakeNotifSpec(
                    7122,
                    "athkar_evening",
                    "حان موعد أذكار المساء 🌆",
                    "اغتنم وقت المساء بحفظ الله وسكينته؛ اضغط للقراءة الآن."
                )
                else -> WakeNotifSpec(
                    7121,
                    "athkar_morning",
                    "حان موعد أذكار الصباح ☀️",
                    "ابدأ يومك بحصن الله وذكره؛ اضغط للقراءة الآن."
                )
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                putExtra("widget_target", target)
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP
                )
            }
            val pi = PendingIntent.getActivity(
                context,
                notifId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val notification = NotificationCompat.Builder(context, WAKE_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()

            nm.notify(notifId, notification)
        } catch (_: Exception) {}
    }

    private data class WakeNotifSpec(
        val notifId: Int,
        val target: String,
        val title: String,
        val body: String
    )
}

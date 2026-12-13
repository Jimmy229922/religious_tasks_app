package com.jimmy.religiousapp

import android.app.ActivityOptions
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

class AthkarAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val EXTRA_IS_MORNING = "is_morning"
        const val EXTRA_BUBBLE_MODE = "bubble_mode"
        const val MODE_MORNING = "ATHKAR_MORNING"
        const val MODE_EVENING = "ATHKAR_EVENING"
        const val MODE_SURAH_MULK = "SURAH_MULK"
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_AUTO_FULLSCREEN = "flutter.auto_athkar_fullscreen_enabled_v1"
        private const val KEY_ACTIVE_OVERLAY_MODE = "flutter.active_overlay_mode_v1"
        private const val FULLSCREEN_CHANNEL_ID = "athkar_auto_screen_channel"
        private const val FULLSCREEN_NOTIFICATION_ID = 7110
        private const val BUBBLE_FALLBACK_CHANNEL_ID = "athkar_bubble_fallback_channel"

        fun postBubbleFallbackNotification(context: Context, mode: String) {
            try {
                val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    val channel = NotificationChannel(
                        BUBBLE_FALLBACK_CHANNEL_ID,
                        "تذكير الأذكار وسورة الملك",
                        NotificationManager.IMPORTANCE_HIGH
                    ).apply {
                        description = "تنبيه تلقائي لمواعيد أذكار الصباح والمساء وسورة الملك"
                        enableVibration(true)
                        lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                        setSound(
                            soundUri,
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                        )
                    }
                    manager.createNotificationChannel(channel)
                }

                val target = when (mode) {
                    MODE_SURAH_MULK -> "surah_mulk"
                    MODE_EVENING -> "athkar_evening"
                    else -> "athkar_morning"
                }
                val reqCode = when (mode) {
                    MODE_SURAH_MULK -> 9073
                    MODE_EVENING -> 9072
                    else -> 9071
                }
                val notifId = when (mode) {
                    MODE_SURAH_MULK -> 7115
                    MODE_EVENING -> 7114
                    else -> 7113
                }
                val title = when (mode) {
                    MODE_SURAH_MULK -> "حان وقت سورة الملك 🌙"
                    MODE_EVENING -> "حان وقت أذكار المساء 🌆"
                    else -> "حان وقت أذكار الصباح ☀️"
                }
                val body = when (mode) {
                    MODE_SURAH_MULK -> "اضغط لقراءة سورة الملك قبل النوم الآن"
                    MODE_EVENING -> "اضغط لفتح أذكار المساء الآن"
                    else -> "اضغط لفتح أذكار الصباح الآن"
                }

                val launchIntent = Intent(context, MainActivity::class.java).apply {
                    putExtra("widget_target", target)
                    addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP
                    )
                }
                val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    reqCode,
                    launchIntent,
                    pendingFlags
                )

                val notification = NotificationCompat.Builder(context, BUBBLE_FALLBACK_CHANNEL_ID)
                    .setSmallIcon(R.mipmap.ic_launcher)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setCategory(NotificationCompat.CATEGORY_REMINDER)
                    .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                    .setAutoCancel(true)
                    .setContentIntent(pendingIntent)
                    .build()

                manager.notify(notifId, notification)
            } catch (_: Exception) {}
        }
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
        val nowMs = System.currentTimeMillis()
        val lastTriggerMs = try {
            flutterPrefs.getLong("flutter.last_bubble_trigger_${mode}_ms", 0L)
        } catch (_: Exception) {
            0L
        }
        if (lastTriggerMs > 0L && (nowMs - lastTriggerMs) < 180_000L) {
            return
        }
        flutterPrefs.edit().putLong("flutter.last_bubble_trigger_${mode}_ms", nowMs).apply()

        if (mode == MODE_SURAH_MULK) {
            launchFloatingBubble(appContext, flutterPrefs, mode)
            return
        }

        val fullscreenEnabled = flutterPrefs.getBoolean(KEY_AUTO_FULLSCREEN, false)
        val isMorning = mode == MODE_MORNING

        if (fullscreenEnabled) {
            launchFullscreenAthkar(appContext, isMorning)
        } else {
            launchFloatingBubble(appContext, flutterPrefs, mode)
        }
    }

    private fun launchFullscreenAthkar(appContext: Context, isMorning: Boolean) {
        val target = if (isMorning) "athkar_auto_morning" else "athkar_auto_evening"

        val launchIntent = Intent(appContext, MainActivity::class.java).apply {
            putExtra("widget_target", target)
            putExtra("from_athkar_alarm", true)
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
        }

        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pendingIntent = PendingIntent.getActivity(
            appContext,
            if (isMorning) 7111 else 7112,
            launchIntent,
            pendingFlags
        )

        var launched = false
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val options = ActivityOptions.makeBasic().apply {
                    setPendingIntentBackgroundActivityStartMode(
                        ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
                    )
                }
                pendingIntent.send(appContext, 0, null, null, null, null, options.toBundle())
            } else {
                pendingIntent.send()
            }
            launched = true
        } catch (_: Exception) {}

        if (!launched) {
            try {
                appContext.startActivity(launchIntent)
                launched = true
            } catch (_: Exception) {}
        }

        postFullscreenFallbackNotification(appContext, isMorning, pendingIntent)
    }

    private fun postFullscreenFallbackNotification(
        context: Context,
        isMorning: Boolean,
        pendingIntent: PendingIntent
    ) {
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                val channel = NotificationChannel(
                    FULLSCREEN_CHANNEL_ID,
                    "شاشة الأذكار الصوتية",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "تنبيه موعد أذكار الصباح والمساء الصوتية"
                    enableVibration(true)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                    setSound(
                        soundUri,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                }
                manager.createNotificationChannel(channel)
            }

            val title = if (isMorning) "حان وقت أذكار الصباح" else "حان وقت أذكار المساء"
            val body = "اضغط لفتح شاشة الأذكار الصوتية الآن"
            val notification = NotificationCompat.Builder(context, FULLSCREEN_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            manager.notify(FULLSCREEN_NOTIFICATION_ID + if (isMorning) 0 else 1, notification)
        } catch (_: Exception) {}
    }

    private fun launchFloatingBubble(
        appContext: Context,
        flutterPrefs: android.content.SharedPreferences,
        mode: String
    ) {
        val canDraw = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(appContext)
        } else {
            true
        }
        if (!canDraw) {
            postBubbleFallbackNotification(appContext, mode)
            return
        }

        try {
            val pm = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
            val wakeLock = pm?.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "religiousapp:AthkarBubbleWake"
            )
            wakeLock?.acquire(8000L)
        } catch (_: Exception) {}

        flutterPrefs.edit().putString(KEY_ACTIVE_OVERLAY_MODE, mode).apply()

        val serviceIntent = Intent(appContext, AthkarBubbleTriggerService::class.java).apply {
            putExtra(EXTRA_BUBBLE_MODE, mode)
            putExtra(EXTRA_IS_MORNING, mode == MODE_MORNING)
        }
        try {
            ContextCompat.startForegroundService(appContext, serviceIntent)
        } catch (_: Exception) {
            postBubbleFallbackNotification(appContext, mode)
        }
    }
}

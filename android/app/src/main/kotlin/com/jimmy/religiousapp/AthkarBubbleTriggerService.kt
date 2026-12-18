package com.jimmy.religiousapp

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import androidx.core.app.NotificationCompat

class AthkarBubbleTriggerService : Service() {
    companion object {
        private const val CHANNEL_ID = "athkar_bubble_trigger_channel"
        private const val NOTIFICATION_ID = 7120
        const val EXTRA_DELAY_MS = "delay_ms"
        const val EXTRA_FROM_FCM = "from_fcm"
    }

    private val handler = Handler(Looper.getMainLooper())
    private var promotedAtElapsedMs: Long = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("رفيق المسلم")
            .setContentText("تجهيز النافذة العائمة للأذكار")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .build()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            promotedAtElapsedMs = SystemClock.elapsedRealtime()
        } catch (_: Exception) {}
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val mode = intent?.getStringExtra(AthkarAlarmReceiver.EXTRA_BUBBLE_MODE)?.trim().orEmpty()
        val delayMs = (intent?.getLongExtra(EXTRA_DELAY_MS, 0L) ?: 0L).coerceIn(0L, 20_000L)
        handler.removeCallbacksAndMessages(null)

        val showBlock = {
            if (mode == FloatingDhikrAlarmReceiver.MODE_DHIKR) {
                NativeOverlayController.showDhikrOverlay(applicationContext, null)
            } else if (mode == AthkarAlarmReceiver.MODE_MORNING ||
                mode == AthkarAlarmReceiver.MODE_EVENING ||
                mode == AthkarAlarmReceiver.MODE_SURAH_MULK
            ) {
                NativeOverlayController.showAthkarBubble(applicationContext, mode)
            }
            finishSafely()
        }

        if (delayMs > 0L) {
            handler.postDelayed(showBlock, delayMs)
        } else {
            showBlock()
        }

        return START_NOT_STICKY
    }

    private fun finishSafely() {
        val elapsed = SystemClock.elapsedRealtime() - promotedAtElapsedMs
        val remaining = (450L - elapsed).coerceAtLeast(0L)
        handler.postDelayed({
            stopForegroundCompat()
            stopSelf()
        }, remaining)
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_ID,
            "تشغيل النافذة العائمة للأذكار",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(channel)
    }
}

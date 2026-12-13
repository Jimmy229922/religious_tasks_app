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
import androidx.core.app.NotificationCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineGroup
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class AthkarBubbleTriggerService : Service() {
    companion object {
        private const val CHANNEL_ID = "athkar_bubble_trigger_channel"
        private const val NOTIFICATION_ID = 7120
        private const val TRIGGER_CHANNEL = "religious_tasks_app/athkar_bubble_trigger"
        const val EXTRA_DELAY_MS = "delay_ms"
        const val EXTRA_FROM_FCM = "from_fcm"
    }

    private var tempEngine: FlutterEngine? = null
    private val handler = Handler(Looper.getMainLooper())
    private var bubbleConfirmed = false
    private var isFromFcm = false
    private var currentMode = AthkarAlarmReceiver.MODE_MORNING

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("رفيق المسلم")
            .setContentText("تجهيز أيقونة الأذكار العائمة")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val explicitMode = intent?.getStringExtra(AthkarAlarmReceiver.EXTRA_BUBBLE_MODE)
        val isMorning = intent?.getBooleanExtra(AthkarAlarmReceiver.EXTRA_IS_MORNING, true) ?: true
        val mode = if (!explicitMode.isNullOrBlank()) {
            explicitMode
        } else if (isMorning) {
            AthkarAlarmReceiver.MODE_MORNING
        } else {
            AthkarAlarmReceiver.MODE_EVENING
        }
        val entrypoint = when (mode) {
            AthkarAlarmReceiver.MODE_SURAH_MULK -> "triggerSurahMulkBubble"
            AthkarAlarmReceiver.MODE_EVENING -> "triggerAthkarBubbleEvening"
            else -> "triggerAthkarBubbleMorning"
        }

        currentMode = mode
        bubbleConfirmed = false
        isFromFcm = intent?.getBooleanExtra(EXTRA_FROM_FCM, false) ?: false
        val delayMs = (intent?.getLongExtra(EXTRA_DELAY_MS, 0L) ?: 0L).coerceIn(0L, 20_000L)
        handler.removeCallbacksAndMessages(null)

        if (delayMs > 0L) {
            handler.postDelayed({
                startOverlayEngine(entrypoint)
            }, delayMs)
        } else {
            startOverlayEngine(entrypoint)
        }

        return START_NOT_STICKY
    }

    private fun startOverlayEngine(entrypoint: String) {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            if (!loader.initialized()) {
                loader.startInitialization(applicationContext)
            }
            loader.ensureInitializationComplete(applicationContext, null)

            tempEngine?.destroy()
            val group = FlutterEngineGroup(applicationContext)
            val dartEntrypoint = DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(),
                entrypoint
            )
            val engine = group.createAndRunEngine(applicationContext, dartEntrypoint)
            tempEngine = engine

            MethodChannel(engine.dartExecutor.binaryMessenger, TRIGGER_CHANNEL)
                .setMethodCallHandler { call, result ->
                    if (call.method == "notifyBubbleShown") {
                        bubbleConfirmed = true
                        handler.removeCallbacksAndMessages(null)
                        handler.postDelayed({
                            stopForegroundCompat()
                            stopSelf()
                        }, 450L)
                        result.success(null)
                    } else {
                        result.notImplemented()
                    }
                }
        } catch (_: Exception) {
            if (!isFromFcm) {
                AthkarAlarmReceiver.postBubbleFallbackNotification(applicationContext, currentMode)
            }
        }

        handler.postDelayed({
            if (!bubbleConfirmed && !isFromFcm) {
                AthkarAlarmReceiver.postBubbleFallbackNotification(applicationContext, currentMode)
            }
            stopForegroundCompat()
            stopSelf()
        }, 6500L)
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
        try {
            tempEngine?.destroy()
        } catch (_: Exception) {}
        tempEngine = null
        super.onDestroy()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_ID,
            "تشغيل أيقونة الأذكار",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(channel)
    }
}

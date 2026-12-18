package com.jimmy.religiousapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.util.Log

class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val prayerKey = intent.getStringExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY) ?: "fajr"
        val prayerName = intent.getStringExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME) ?: "الصلاة"
        val soundType = intent.getIntExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, 0)
        val moazzenId = intent.getStringExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID) ?: "default"
        val isSalawat = (soundType == 99 || prayerKey.lowercase() == "salawat")

        if (isSalawat) {
            val shouldPlayNow = NativeAdhanScheduler.onSalawatAlarmTriggered(context.applicationContext)
            if (!shouldPlayNow) {
                return
            }
            try {
                val pm = context.applicationContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
                val wakeLock = pm?.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK,
                    "religiousapp:SalawatWake"
                )
                wakeLock?.acquire(12_000L)
            } catch (_: Exception) {}
        } else {
            requestWidgetUpdate(context, PrayerWidgetProvider::class.java)
        }

        // For silent prayer notifications, post directly without starting a background FGS
        if (soundType == 0) {
            AdhanPlaybackService.postAlertNotification(
                context = context,
                prayerKey = prayerKey,
                prayerName = prayerName,
                playSound = false
            )
            return
        }

        val isOreoOrHigher = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
        val serviceIntent = Intent(context, AdhanPlaybackService::class.java).apply {
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, prayerKey)
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, soundType)
            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, moazzenId)
            putExtra(AdhanPlaybackService.EXTRA_STARTED_IN_FOREGROUND, isOreoOrHigher)
        }

        try {
            if (isOreoOrHigher) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        } catch (e: Exception) {
            // Fallback for Android 12+ / strict OEMs if background FGS start was denied:
            // Guarantee the user still receives a visible & audible notification.
            Log.e("AdhanAlarmReceiver", "FGS start blocked, posting fallback notification: ${e.message}")
            AdhanPlaybackService.postAlertNotification(
                context = context,
                prayerKey = prayerKey,
                prayerName = prayerName,
                playSound = true
            )
        }
    }
}

package com.jimmy.religiousapp

import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import flutter.overlay.window.flutter_overlay_window.OverlayService

class AthkarOverlayLaunchReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        val mode = prefs.getString("athkar_overlay_launch_mode", "ATHKAR_MORNING")
        val target = when (mode) {
            "SURAH_MULK" -> "surah_mulk"
            "ATHKAR_EVENING" -> "athkar_evening"
            else -> "athkar_morning"
        }
        val activityReqCode = when (mode) {
            "SURAH_MULK" -> 9073
            "ATHKAR_EVENING" -> 9072
            else -> 9071
        }

        try {
            appContext.stopService(Intent(appContext, OverlayService::class.java))
        } catch (_: Exception) {}

        val launchIntent = Intent(appContext, MainActivity::class.java).apply {
            putExtra("widget_target", target)
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
        }

        var launched = false
        try {
            val pendingIntent = PendingIntent.getActivity(
                appContext,
                activityReqCode,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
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
            } catch (_: Exception) {}
        }
    }
}

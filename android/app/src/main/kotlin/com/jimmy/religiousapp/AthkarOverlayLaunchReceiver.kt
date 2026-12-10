package com.jimmy.religiousapp

import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import flutter.overlay.window.flutter_overlay_window.OverlayService

class AthkarOverlayLaunchReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        val mode = prefs.getString("athkar_overlay_launch_mode", "ATHKAR_MORNING")
        val isMorning = mode != "ATHKAR_EVENING"
        val deepLink = if (isMorning) "rafiq://athkar/morning" else "rafiq://athkar/evening"
        val target = if (isMorning) "athkar_morning" else "athkar_evening"

        val launchIntent = Intent(appContext, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse(deepLink)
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
                if (isMorning) 9071 else 9072,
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

        val pending = goAsync()
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                appContext.stopService(Intent(appContext, OverlayService::class.java))
            } catch (_: Exception) {}
            pending.finish()
        }, 700)
    }
}

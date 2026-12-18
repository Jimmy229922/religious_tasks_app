package com.jimmy.religiousapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class FloatingDhikrAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val MODE_DHIKR = "DHIKR"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        val shouldTriggerNow = NativeAdhanScheduler.onFloatingDhikrAlarmTriggered(appContext)
        if (!shouldTriggerNow) {
            return
        }

        if (!NativeOverlayController.canDrawOverlays(appContext)) {
            return
        }

        NativeOverlayController.showDhikrOverlay(appContext, null)
    }
}

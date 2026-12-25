package com.jimmy.religiousapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AthkarFocusGuardWakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AthkarFocusGuardService.syncState(context.applicationContext)
    }
}

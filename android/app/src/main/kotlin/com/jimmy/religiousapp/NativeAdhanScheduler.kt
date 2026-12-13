package com.jimmy.religiousapp

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

object NativeAdhanScheduler {
    private const val PREFS_NAME = "NativeScheduledAlarms"
    private const val KEY_ALARMS_MAP = "alarms_map_v1"
    private const val ATHKAR_PREFS_NAME = "NativeScheduledAthkarAlarms"
    private const val KEY_ATHKAR_ALARMS_MAP = "athkar_alarms_map_v1"
    const val ATHKAR_MORNING_REQUEST_CODE = 7101
    const val ATHKAR_EVENING_REQUEST_CODE = 7102
    const val SURAH_MULK_REQUEST_CODE = 7103

    fun schedule(
        context: Context,
        requestCode: Int,
        prayerKey: String,
        prayerName: String,
        timeMillis: Long,
        soundType: Int,
        moazzenId: String
    ) {
        saveAlarmRecord(context, requestCode, prayerKey, prayerName, timeMillis, soundType, moazzenId)
        scheduleInternal(context, requestCode, prayerKey, prayerName, timeMillis, soundType, moazzenId)
    }

    private fun scheduleInternal(
        context: Context,
        requestCode: Int,
        prayerKey: String,
        prayerName: String,
        timeMillis: Long,
        soundType: Int,
        moazzenId: String
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pendingIntent = pendingIntent(context, requestCode, prayerKey, prayerName, soundType, moazzenId)

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (alarmManager.canScheduleExactAlarms()) {
                    val info = AlarmManager.AlarmClockInfo(timeMillis, pendingIntent)
                    alarmManager.setAlarmClock(info, pendingIntent)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pendingIntent)
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pendingIntent)
            } else {
                val info = AlarmManager.AlarmClockInfo(timeMillis, pendingIntent)
                alarmManager.setAlarmClock(info, pendingIntent)
            }
        } catch (_: Exception) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pendingIntent)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, timeMillis, pendingIntent)
            }
        }
    }

    fun cancel(context: Context, requestCode: Int) {
        removeAlarmRecord(context, requestCode)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(pendingIntent(context, requestCode, "", "", 0, "default"))
    }

    fun reschedulePersistedAlarms(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ALARMS_MAP, null)
        if (raw != null) {
            val now = System.currentTimeMillis()
            try {
                val map = JSONObject(raw)
                val updated = JSONObject()
                val keys = map.keys()
                while (keys.hasNext()) {
                    val reqKey = keys.next()
                    val reqCode = reqKey.toIntOrNull() ?: continue
                    val obj = map.optJSONObject(reqKey) ?: continue
                    val timeMillis = obj.optLong("timeMillis", 0L)
                    if (timeMillis <= now + 1000L) continue

                    val prayerKey = obj.optString("prayerKey", "fajr")
                    val prayerName = obj.optString("prayerName", "الصلاة")
                    val soundType = obj.optInt("soundType", 0)
                    val moazzenId = obj.optString("moazzenId", "default")

                    scheduleInternal(context, reqCode, prayerKey, prayerName, timeMillis, soundType, moazzenId)
                    updated.put(reqKey, obj)
                }
                prefs.edit().putString(KEY_ALARMS_MAP, updated.toString()).apply()
            } catch (_: Exception) {
            }
        }
        reschedulePersistedAthkarAlarms(context)
    }

    fun scheduleAthkar(
        context: Context,
        requestCode: Int,
        mode: String,
        timeMillis: Long
    ) {
        saveAthkarRecord(context, requestCode, mode, timeMillis)
        scheduleAthkarInternal(context, requestCode, mode, timeMillis)
    }

    fun cancelAthkar(context: Context, requestCode: Int) {
        removeAthkarRecord(context, requestCode)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(athkarPendingIntent(context, requestCode, AthkarAlarmReceiver.MODE_MORNING))
    }

    fun rescheduleNextAthkarDay(
        context: Context,
        requestCode: Int,
        mode: String
    ) {
        val prefs = context.getSharedPreferences(ATHKAR_PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ATHKAR_ALARMS_MAP, null) ?: return
        try {
            val map = JSONObject(raw)
            val obj = map.optJSONObject(requestCode.toString()) ?: return
            var nextMillis = obj.optLong("timeMillis", 0L) + 86_400_000L
            val now = System.currentTimeMillis()
            while (nextMillis <= now + 60_000L) {
                nextMillis += 86_400_000L
            }
            scheduleAthkar(context, requestCode, mode, nextMillis)
        } catch (_: Exception) {}
    }

    private fun reschedulePersistedAthkarAlarms(context: Context) {
        val prefs = context.getSharedPreferences(ATHKAR_PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ATHKAR_ALARMS_MAP, null) ?: return
        val now = System.currentTimeMillis()
        try {
            val map = JSONObject(raw)
            val updated = JSONObject()
            val keys = map.keys()
            while (keys.hasNext()) {
                val reqKey = keys.next()
                val reqCode = reqKey.toIntOrNull() ?: continue
                val obj = map.optJSONObject(reqKey) ?: continue
                var timeMillis = obj.optLong("timeMillis", 0L)
                val storedMode = obj.optString("mode", "")
                val mode = if (storedMode.isNotEmpty()) {
                    storedMode
                } else {
                    when {
                        reqCode == SURAH_MULK_REQUEST_CODE -> AthkarAlarmReceiver.MODE_SURAH_MULK
                        obj.optBoolean("isMorning", reqCode == ATHKAR_MORNING_REQUEST_CODE) -> AthkarAlarmReceiver.MODE_MORNING
                        else -> AthkarAlarmReceiver.MODE_EVENING
                    }
                }
                while (timeMillis in 1L..now) {
                    timeMillis += 86_400_000L
                }
                if (timeMillis <= now) continue
                obj.put("mode", mode)
                obj.put("timeMillis", timeMillis)
                scheduleAthkarInternal(context, reqCode, mode, timeMillis)
                updated.put(reqKey, obj)
            }
            prefs.edit().putString(KEY_ATHKAR_ALARMS_MAP, updated.toString()).apply()
        } catch (_: Exception) {}
    }

    private fun scheduleAthkarInternal(
        context: Context,
        requestCode: Int,
        mode: String,
        timeMillis: Long
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = athkarPendingIntent(context, requestCode, mode)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setAlarmClock(AlarmManager.AlarmClockInfo(timeMillis, pi), pi)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pi)
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pi)
            } else {
                alarmManager.setAlarmClock(AlarmManager.AlarmClockInfo(timeMillis, pi), pi)
            }
        } catch (_: Exception) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pi)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, timeMillis, pi)
            }
        }
    }

    private fun saveAthkarRecord(
        context: Context,
        requestCode: Int,
        mode: String,
        timeMillis: Long
    ) {
        try {
            val prefs = context.getSharedPreferences(ATHKAR_PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ATHKAR_ALARMS_MAP, null)
            val map = if (raw != null) JSONObject(raw) else JSONObject()
            val entry = JSONObject().apply {
                put("mode", mode)
                put("isMorning", mode == AthkarAlarmReceiver.MODE_MORNING)
                put("timeMillis", timeMillis)
            }
            map.put(requestCode.toString(), entry)
            prefs.edit().putString(KEY_ATHKAR_ALARMS_MAP, map.toString()).apply()
        } catch (_: Exception) {}
    }

    private fun removeAthkarRecord(context: Context, requestCode: Int) {
        try {
            val prefs = context.getSharedPreferences(ATHKAR_PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ATHKAR_ALARMS_MAP, null) ?: return
            val map = JSONObject(raw)
            map.remove(requestCode.toString())
            prefs.edit().putString(KEY_ATHKAR_ALARMS_MAP, map.toString()).apply()
        } catch (_: Exception) {}
    }

    private fun athkarPendingIntent(
        context: Context,
        requestCode: Int,
        mode: String
    ): PendingIntent {
        val intent = Intent(context, AthkarAlarmReceiver::class.java).apply {
            putExtra(AthkarAlarmReceiver.EXTRA_BUBBLE_MODE, mode)
            putExtra(AthkarAlarmReceiver.EXTRA_IS_MORNING, mode == AthkarAlarmReceiver.MODE_MORNING)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        return PendingIntent.getBroadcast(context, requestCode, intent, flags)
    }

    private fun saveAlarmRecord(
        context: Context,
        requestCode: Int,
        prayerKey: String,
        prayerName: String,
        timeMillis: Long,
        soundType: Int,
        moazzenId: String
    ) {
        try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ALARMS_MAP, null)
            val map = if (raw != null) JSONObject(raw) else JSONObject()

            val now = System.currentTimeMillis()
            val cleaned = JSONObject()
            val existingKeys = map.keys()
            while (existingKeys.hasNext()) {
                val k = existingKeys.next()
                val item = map.optJSONObject(k) ?: continue
                if (item.optLong("timeMillis", 0L) > now) {
                    cleaned.put(k, item)
                }
            }

            val entry = JSONObject().apply {
                put("prayerKey", prayerKey)
                put("prayerName", prayerName)
                put("timeMillis", timeMillis)
                put("soundType", soundType)
                put("moazzenId", moazzenId)
            }
            cleaned.put(requestCode.toString(), entry)
            prefs.edit().putString(KEY_ALARMS_MAP, cleaned.toString()).apply()
        } catch (_: Exception) {
        }
    }

    private fun removeAlarmRecord(context: Context, requestCode: Int) {
        try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ALARMS_MAP, null) ?: return
            val map = JSONObject(raw)
            map.remove(requestCode.toString())
            prefs.edit().putString(KEY_ALARMS_MAP, map.toString()).apply()
        } catch (_: Exception) {
        }
    }

    private fun pendingIntent(
        context: Context,
        requestCode: Int,
        prayerKey: String,
        prayerName: String,
        soundType: Int,
        moazzenId: String
    ): PendingIntent {
        val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, prayerKey)
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, soundType)
            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, moazzenId)
        }

        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0

        return PendingIntent.getBroadcast(context, requestCode, intent, flags)
    }
}

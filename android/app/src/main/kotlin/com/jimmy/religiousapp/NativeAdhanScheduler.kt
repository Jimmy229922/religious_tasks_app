package com.jimmy.religiousapp

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.util.Calendar

object NativeAdhanScheduler {
    private const val PREFS_NAME = "NativeScheduledAlarms"
    private const val KEY_ALARMS_MAP = "alarms_map_v1"
    private const val ATHKAR_PREFS_NAME = "NativeScheduledAthkarAlarms"
    private const val KEY_ATHKAR_ALARMS_MAP = "athkar_alarms_map_v1"
    private const val SALAWAT_PREFS_NAME = "NativeScheduledSalawat"
    private const val KEY_SALAWAT_CONFIG = "salawat_config_v1"
    private const val KEY_SALAWAT_LEGACY_CLEANED = "legacy_salawat_cleaned_v2"
    private const val FLOATING_DHIKR_PREFS_NAME = "NativeScheduledFloatingDhikr"
    private const val KEY_FLOATING_DHIKR_CONFIG = "floating_dhikr_config_v1"
    private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
    private const val KEY_FLUTTER_LAST_SHOWN_MS = "flutter.last_floating_dhikr_shown_ms_v1"
    private const val KEY_FLUTTER_HOURLY_ENABLED = "flutter.hourly_dhikr_enabled_v1"
    const val ATHKAR_MORNING_REQUEST_CODE = 7101
    const val ATHKAR_EVENING_REQUEST_CODE = 7102
    const val SURAH_MULK_REQUEST_CODE = 7103
    const val SALAWAT_REQUEST_CODE = 6000
    const val FLOATING_DHIKR_REQUEST_CODE = 5000
    private const val SALAWAT_LEGACY_MAX_COUNT = 64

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
        reschedulePersistedSalawatChain(context)
        reschedulePersistedFloatingDhikrChain(context)
    }

    fun scheduleFloatingDhikrChain(
        context: Context,
        enabled: Boolean,
        intervalMinutes: Int,
        anchorMillis: Long,
        quietEnabled: Boolean,
        quietStartHour: Int,
        quietStartMinute: Int,
        quietEndHour: Int,
        quietEndMinute: Int,
        forceResetCycle: Boolean
    ) {
        scheduleRepeatingChain(
            context = context,
            prefsName = FLOATING_DHIKR_PREFS_NAME,
            configKey = KEY_FLOATING_DHIKR_CONFIG,
            enabled = enabled,
            intervalMinutes = intervalMinutes,
            anchorMillis = anchorMillis,
            quietEnabled = quietEnabled,
            quietStartHour = quietStartHour,
            quietStartMinute = quietStartMinute,
            quietEndHour = quietEndHour,
            quietEndMinute = quietEndMinute,
            forceResetCycle = forceResetCycle,
            scheduleAlarm = ::scheduleFloatingDhikrAlarmOnly,
            cancelAlarm = ::cancelFloatingDhikrAlarmOnly
        )
    }

    fun cancelFloatingDhikrChain(context: Context) {
        cancelRepeatingChain(
            context = context,
            prefsName = FLOATING_DHIKR_PREFS_NAME,
            configKey = KEY_FLOATING_DHIKR_CONFIG,
            cancelAlarm = ::cancelFloatingDhikrAlarmOnly
        )
    }

    fun onFloatingDhikrAlarmTriggered(context: Context): Boolean {
        return onRepeatingChainTriggered(
            context = context,
            prefsName = FLOATING_DHIKR_PREFS_NAME,
            configKey = KEY_FLOATING_DHIKR_CONFIG,
            defaultInterval = 15,
            scheduleAlarm = ::scheduleFloatingDhikrAlarmOnly,
            cancelAlarm = ::cancelFloatingDhikrAlarmOnly
        )
    }

    fun onFloatingDhikrFcmTriggered(context: Context): Boolean {
        val prefs = context.getSharedPreferences(FLOATING_DHIKR_PREFS_NAME, Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_FLOATING_DHIKR_CONFIG, null)
        val obj = if (raw != null) try { JSONObject(raw) } catch (_: Exception) { null } else null

        val flutterEnabled = if (flutterPrefs.contains(KEY_FLUTTER_HOURLY_ENABLED)) {
            flutterPrefs.getBoolean(KEY_FLUTTER_HOURLY_ENABLED, true)
        } else {
            true
        }
        val nativeEnabled = obj?.optBoolean("enabled", flutterEnabled) ?: flutterEnabled
        if (!nativeEnabled || !flutterEnabled) {
            cancelFloatingDhikrAlarmOnly(context)
            return false
        }

        val now = System.currentTimeMillis()
        val intervalMinutes = (obj?.optInt("intervalMinutes", 15) ?: 15).coerceAtLeast(1)
        val quietEnabled = obj?.optBoolean("quietEnabled", false) ?: false
        val qStartH = obj?.optInt("quietStartHour", 23) ?: 23
        val qStartM = obj?.optInt("quietStartMinute", 0) ?: 0
        val qEndH = obj?.optInt("quietEndHour", 5) ?: 5
        val qEndM = obj?.optInt("quietEndMinute", 0) ?: 0

        if (isSalawatInQuietHours(now, quietEnabled, qStartH, qStartM, qEndH, qEndM)) {
            return false
        }

        val lastHandledMs = maxOf(
            obj?.optLong("lastHandledMs", 0L) ?: 0L,
            try { flutterPrefs.getLong(KEY_FLUTTER_LAST_SHOWN_MS, 0L) } catch (_: Exception) { 0L }
        )
        val minGapMs = maxOf(45_000L, (intervalMinutes.toLong() * 60_000L * 55L) / 100L)
        if (lastHandledMs > 0L && (now - lastHandledMs) < minGapMs) {
            return false
        }

        val nextMillis = computeNextSalawatTriggerMillis(
            anchorMillis = now,
            intervalMinutes = intervalMinutes,
            afterMillis = now,
            quietEnabled = quietEnabled,
            quietStartHour = qStartH,
            quietStartMinute = qStartM,
            quietEndHour = qEndH,
            quietEndMinute = qEndM
        )

        saveChainConfig(
            prefs = prefs,
            configKey = KEY_FLOATING_DHIKR_CONFIG,
            enabled = true,
            intervalMinutes = intervalMinutes,
            anchorMillis = now,
            nextTriggerMillis = nextMillis,
            quietEnabled = quietEnabled,
            quietStartHour = qStartH,
            quietStartMinute = qStartM,
            quietEndHour = qEndH,
            quietEndMinute = qEndM,
            lastHandledMs = now
        )
        if (nextMillis > now) {
            scheduleFloatingDhikrAlarmOnly(context, nextMillis)
        }
        return true
    }

    private fun reschedulePersistedFloatingDhikrChain(context: Context) {
        reschedulePersistedRepeatingChain(
            context = context,
            prefsName = FLOATING_DHIKR_PREFS_NAME,
            configKey = KEY_FLOATING_DHIKR_CONFIG,
            defaultInterval = 15,
            scheduleAlarm = ::scheduleFloatingDhikrAlarmOnly
        )
    }

    private fun scheduleFloatingDhikrAlarmOnly(context: Context, timeMillis: Long) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = floatingDhikrPendingIntent(context)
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

    private fun cancelFloatingDhikrAlarmOnly(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(floatingDhikrPendingIntent(context))
    }

    private fun floatingDhikrPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, FloatingDhikrAlarmReceiver::class.java)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        return PendingIntent.getBroadcast(context, FLOATING_DHIKR_REQUEST_CODE, intent, flags)
    }

    fun scheduleSalawatChain(
        context: Context,
        enabled: Boolean,
        intervalMinutes: Int,
        anchorMillis: Long,
        quietEnabled: Boolean,
        quietStartHour: Int,
        quietStartMinute: Int,
        quietEndHour: Int,
        quietEndMinute: Int,
        forceResetCycle: Boolean
    ) {
        cleanupLegacySalawatAlarmsIfNeeded(context)
        scheduleRepeatingChain(
            context = context,
            prefsName = SALAWAT_PREFS_NAME,
            configKey = KEY_SALAWAT_CONFIG,
            enabled = enabled,
            intervalMinutes = intervalMinutes,
            anchorMillis = anchorMillis,
            quietEnabled = quietEnabled,
            quietStartHour = quietStartHour,
            quietStartMinute = quietStartMinute,
            quietEndHour = quietEndHour,
            quietEndMinute = quietEndMinute,
            forceResetCycle = forceResetCycle,
            scheduleAlarm = ::scheduleSalawatAlarmOnly,
            cancelAlarm = ::cancelSalawatAlarmOnly
        )
    }

    fun cancelSalawatChain(context: Context) {
        cleanupLegacySalawatAlarmsIfNeeded(context)
        cancelRepeatingChain(
            context = context,
            prefsName = SALAWAT_PREFS_NAME,
            configKey = KEY_SALAWAT_CONFIG,
            cancelAlarm = ::cancelSalawatAlarmOnly
        )
    }

    fun onSalawatAlarmTriggered(context: Context): Boolean {
        return onRepeatingChainTriggered(
            context = context,
            prefsName = SALAWAT_PREFS_NAME,
            configKey = KEY_SALAWAT_CONFIG,
            defaultInterval = 15,
            scheduleAlarm = ::scheduleSalawatAlarmOnly,
            cancelAlarm = ::cancelSalawatAlarmOnly
        )
    }

    private fun reschedulePersistedSalawatChain(context: Context) {
        reschedulePersistedRepeatingChain(
            context = context,
            prefsName = SALAWAT_PREFS_NAME,
            configKey = KEY_SALAWAT_CONFIG,
            defaultInterval = 15,
            scheduleAlarm = ::scheduleSalawatAlarmOnly
        )
    }

    private fun scheduleRepeatingChain(
        context: Context,
        prefsName: String,
        configKey: String,
        enabled: Boolean,
        intervalMinutes: Int,
        anchorMillis: Long,
        quietEnabled: Boolean,
        quietStartHour: Int,
        quietStartMinute: Int,
        quietEndHour: Int,
        quietEndMinute: Int,
        forceResetCycle: Boolean,
        scheduleAlarm: (Context, Long) -> Unit,
        cancelAlarm: (Context) -> Unit
    ) {
        val prefs = context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        if (!enabled) {
            saveChainConfig(
                prefs = prefs,
                configKey = configKey,
                enabled = false,
                intervalMinutes = intervalMinutes.coerceAtLeast(1),
                anchorMillis = anchorMillis,
                nextTriggerMillis = 0L,
                quietEnabled = quietEnabled,
                quietStartHour = quietStartHour,
                quietStartMinute = quietStartMinute,
                quietEndHour = quietEndHour,
                quietEndMinute = quietEndMinute
            )
            cancelAlarm(context)
            return
        }

        val now = System.currentTimeMillis()
        val safeInterval = intervalMinutes.coerceAtLeast(1)
        val existingRaw = prefs.getString(configKey, null)
        val existing = if (existingRaw != null) try { JSONObject(existingRaw) } catch (_: Exception) { null } else null

        val effectiveAnchor = if (
            !forceResetCycle &&
            existing != null &&
            existing.optBoolean("enabled", false) &&
            existing.optInt("intervalMinutes", 0) == safeInterval &&
            existing.optLong("anchorMillis", 0L) > 0L
        ) {
            existing.optLong("anchorMillis", anchorMillis)
        } else if (anchorMillis > 0L) {
            anchorMillis
        } else {
            now
        }

        val nextMillis = computeNextSalawatTriggerMillis(
            anchorMillis = effectiveAnchor,
            intervalMinutes = safeInterval,
            afterMillis = now,
            quietEnabled = quietEnabled,
            quietStartHour = quietStartHour,
            quietStartMinute = quietStartMinute,
            quietEndHour = quietEndHour,
            quietEndMinute = quietEndMinute
        )

        saveChainConfig(
            prefs = prefs,
            configKey = configKey,
            enabled = true,
            intervalMinutes = safeInterval,
            anchorMillis = effectiveAnchor,
            nextTriggerMillis = nextMillis,
            quietEnabled = quietEnabled,
            quietStartHour = quietStartHour,
            quietStartMinute = quietStartMinute,
            quietEndHour = quietEndHour,
            quietEndMinute = quietEndMinute,
            lastHandledMs = existing?.optLong("lastHandledMs", 0L) ?: 0L
        )

        if (nextMillis > now) {
            scheduleAlarm(context, nextMillis)
        } else {
            cancelAlarm(context)
        }
    }

    private fun cancelRepeatingChain(
        context: Context,
        prefsName: String,
        configKey: String,
        cancelAlarm: (Context) -> Unit
    ) {
        val prefs = context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val existingRaw = prefs.getString(configKey, null)
        if (existingRaw != null) {
            try {
                val obj = JSONObject(existingRaw)
                obj.put("enabled", false)
                obj.put("nextTriggerMillis", 0L)
                prefs.edit().putString(configKey, obj.toString()).apply()
            } catch (_: Exception) {}
        }
        cancelAlarm(context)
    }

    private fun onRepeatingChainTriggered(
        context: Context,
        prefsName: String,
        configKey: String,
        defaultInterval: Int,
        scheduleAlarm: (Context, Long) -> Unit,
        cancelAlarm: (Context) -> Unit
    ): Boolean {
        val prefs = context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val raw = prefs.getString(configKey, null) ?: return false
        return try {
            val obj = JSONObject(raw)
            if (!obj.optBoolean("enabled", false)) {
                cancelAlarm(context)
                return false
            }

            val now = System.currentTimeMillis()
            val intervalMinutes = obj.optInt("intervalMinutes", defaultInterval).coerceAtLeast(1)
            val anchorMillis = obj.optLong("anchorMillis", now).let { if (it > 0L) it else now }
            val scheduledMillis = obj.optLong("nextTriggerMillis", now)
            val quietEnabled = obj.optBoolean("quietEnabled", false)
            val qStartH = obj.optInt("quietStartHour", 23)
            val qStartM = obj.optInt("quietStartMinute", 0)
            val qEndH = obj.optInt("quietEndHour", 5)
            val qEndM = obj.optInt("quietEndMinute", 0)

            val nextMillis = computeNextSalawatTriggerMillis(
                anchorMillis = anchorMillis,
                intervalMinutes = intervalMinutes,
                afterMillis = maxOf(now, scheduledMillis),
                quietEnabled = quietEnabled,
                quietStartHour = qStartH,
                quietStartMinute = qStartM,
                quietEndHour = qEndH,
                quietEndMinute = qEndM
            )

            val inQuietHours = isSalawatInQuietHours(now, quietEnabled, qStartH, qStartM, qEndH, qEndM)
            var recentlyHandled = false
            if (configKey == KEY_FLOATING_DHIKR_CONFIG) {
                val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val lastHandledMs = maxOf(
                    obj.optLong("lastHandledMs", 0L),
                    try { flutterPrefs.getLong(KEY_FLUTTER_LAST_SHOWN_MS, 0L) } catch (_: Exception) { 0L }
                )
                val minGapMs = maxOf(45_000L, (intervalMinutes.toLong() * 60_000L * 55L) / 100L)
                recentlyHandled = lastHandledMs > 0L && (now - lastHandledMs) < minGapMs
                if (!inQuietHours && !recentlyHandled) {
                    obj.put("lastHandledMs", now)
                }
            } else if (configKey == KEY_SALAWAT_CONFIG) {
                val lastHandledMs = obj.optLong("lastHandledMs", 0L)
                val minGapMs = maxOf(30_000L, (intervalMinutes.toLong() * 60_000L * 45L) / 100L)
                recentlyHandled = lastHandledMs > 0L && (now - lastHandledMs) < minGapMs
                if (!inQuietHours && !recentlyHandled) {
                    obj.put("lastHandledMs", now)
                }
            }

            obj.put("nextTriggerMillis", nextMillis)
            prefs.edit().putString(configKey, obj.toString()).apply()

            if (nextMillis > now) {
                scheduleAlarm(context, nextMillis)
            }

            !inQuietHours && !recentlyHandled
        } catch (_: Exception) {
            true
        }
    }

    private fun reschedulePersistedRepeatingChain(
        context: Context,
        prefsName: String,
        configKey: String,
        defaultInterval: Int,
        scheduleAlarm: (Context, Long) -> Unit
    ) {
        val prefs = context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val raw = prefs.getString(configKey, null) ?: return
        try {
            val obj = JSONObject(raw)
            if (!obj.optBoolean("enabled", false)) return
            val now = System.currentTimeMillis()
            val intervalMinutes = obj.optInt("intervalMinutes", defaultInterval).coerceAtLeast(1)
            val anchorMillis = obj.optLong("anchorMillis", now).let { if (it > 0L) it else now }
            val quietEnabled = obj.optBoolean("quietEnabled", false)
            val qStartH = obj.optInt("quietStartHour", 23)
            val qStartM = obj.optInt("quietStartMinute", 0)
            val qEndH = obj.optInt("quietEndHour", 5)
            val qEndM = obj.optInt("quietEndMinute", 0)

            val nextMillis = computeNextSalawatTriggerMillis(
                anchorMillis = anchorMillis,
                intervalMinutes = intervalMinutes,
                afterMillis = now,
                quietEnabled = quietEnabled,
                quietStartHour = qStartH,
                quietStartMinute = qStartM,
                quietEndHour = qEndH,
                quietEndMinute = qEndM
            )
            obj.put("nextTriggerMillis", nextMillis)
            prefs.edit().putString(configKey, obj.toString()).apply()
            if (nextMillis > now) {
                scheduleAlarm(context, nextMillis)
            }
        } catch (_: Exception) {}
    }

    private fun saveChainConfig(
        prefs: android.content.SharedPreferences,
        configKey: String,
        enabled: Boolean,
        intervalMinutes: Int,
        anchorMillis: Long,
        nextTriggerMillis: Long,
        quietEnabled: Boolean,
        quietStartHour: Int,
        quietStartMinute: Int,
        quietEndHour: Int,
        quietEndMinute: Int,
        lastHandledMs: Long = 0L
    ) {
        try {
            val obj = JSONObject().apply {
                put("enabled", enabled)
                put("intervalMinutes", intervalMinutes)
                put("anchorMillis", anchorMillis)
                put("nextTriggerMillis", nextTriggerMillis)
                put("quietEnabled", quietEnabled)
                put("quietStartHour", quietStartHour)
                put("quietStartMinute", quietStartMinute)
                put("quietEndHour", quietEndHour)
                put("quietEndMinute", quietEndMinute)
                if (lastHandledMs > 0L) {
                    put("lastHandledMs", lastHandledMs)
                }
            }
            prefs.edit().putString(configKey, obj.toString()).apply()
        } catch (_: Exception) {}
    }

    private fun cleanupLegacySalawatAlarmsIfNeeded(context: Context) {
        val salawatPrefs = context.getSharedPreferences(SALAWAT_PREFS_NAME, Context.MODE_PRIVATE)
        if (salawatPrefs.getBoolean(KEY_SALAWAT_LEGACY_CLEANED, false)) return

        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (offset in 0 until SALAWAT_LEGACY_MAX_COUNT) {
            val code = SALAWAT_REQUEST_CODE + offset
            try {
                alarmManager.cancel(
                    pendingIntent(context, code, "salawat", "الصلاة على النبي", 99, "default")
                )
            } catch (_: Exception) {}
        }

        try {
            val alarmPrefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = alarmPrefs.getString(KEY_ALARMS_MAP, null)
            if (raw != null) {
                val map = JSONObject(raw)
                var modified = false
                for (offset in 0 until SALAWAT_LEGACY_MAX_COUNT) {
                    val key = (SALAWAT_REQUEST_CODE + offset).toString()
                    if (map.has(key)) {
                        map.remove(key)
                        modified = true
                    }
                }
                if (modified) {
                    alarmPrefs.edit().putString(KEY_ALARMS_MAP, map.toString()).apply()
                }
            }
        } catch (_: Exception) {}

        salawatPrefs.edit().putBoolean(KEY_SALAWAT_LEGACY_CLEANED, true).apply()
    }

    private fun scheduleSalawatAlarmOnly(context: Context, timeMillis: Long) {
        scheduleInternal(
            context = context,
            requestCode = SALAWAT_REQUEST_CODE,
            prayerKey = "salawat",
            prayerName = "الصلاة على النبي",
            timeMillis = timeMillis,
            soundType = 99,
            moazzenId = "default"
        )
    }

    private fun cancelSalawatAlarmOnly(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(
            pendingIntent(context, SALAWAT_REQUEST_CODE, "salawat", "الصلاة على النبي", 99, "default")
        )
    }

    private fun computeNextSalawatTriggerMillis(
        anchorMillis: Long,
        intervalMinutes: Int,
        afterMillis: Long,
        quietEnabled: Boolean,
        quietStartHour: Int,
        quietStartMinute: Int,
        quietEndHour: Int,
        quietEndMinute: Int
    ): Long {
        val safeInterval = intervalMinutes.coerceAtLeast(1)
        val intervalMs = safeInterval.toLong() * 60_000L
        val safeAfter = maxOf(afterMillis, anchorMillis)
        val steps = ((safeAfter - anchorMillis) / intervalMs) + 1L
        var candidate = anchorMillis + (steps * intervalMs)
        val maxSkips = ((48 * 60) / safeInterval) + 5
        var skips = 0
        while (
            isSalawatInQuietHours(
                candidate,
                quietEnabled,
                quietStartHour,
                quietStartMinute,
                quietEndHour,
                quietEndMinute
            ) && skips < maxSkips
        ) {
            candidate += intervalMs
            skips++
        }
        if (
            isSalawatInQuietHours(
                candidate,
                quietEnabled,
                quietStartHour,
                quietStartMinute,
                quietEndHour,
                quietEndMinute
            )
        ) {
            return 0L
        }
        return candidate
    }

    private fun isSalawatInQuietHours(
        timeMillis: Long,
        quietEnabled: Boolean,
        startHour: Int,
        startMinute: Int,
        endHour: Int,
        endMinute: Int
    ): Boolean {
        if (!quietEnabled) return false
        val startMin = startHour.coerceIn(0, 23) * 60 + startMinute.coerceIn(0, 59)
        val endMin = endHour.coerceIn(0, 23) * 60 + endMinute.coerceIn(0, 59)
        if (startMin == endMin) return false
        val cal = Calendar.getInstance().apply { this.timeInMillis = timeMillis }
        val currentMin = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        return if (startMin < endMin) {
            currentMin in startMin until endMin
        } else {
            currentMin >= startMin || currentMin < endMin
        }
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

    fun cancelAllLegacyAthkarBubbles(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val specs = listOf(
            ATHKAR_MORNING_REQUEST_CODE to AthkarAlarmReceiver.MODE_MORNING,
            ATHKAR_EVENING_REQUEST_CODE to AthkarAlarmReceiver.MODE_EVENING,
            SURAH_MULK_REQUEST_CODE to AthkarAlarmReceiver.MODE_SURAH_MULK
        )
        for ((reqCode, mode) in specs) {
            try {
                alarmManager.cancel(athkarPendingIntent(context, reqCode, mode))
                alarmManager.cancel(athkarPendingIntent(context, reqCode, AthkarAlarmReceiver.MODE_MORNING))
            } catch (_: Exception) {}
        }
        try {
            context.getSharedPreferences(ATHKAR_PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .remove(KEY_ATHKAR_ALARMS_MAP)
                .apply()
        } catch (_: Exception) {}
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

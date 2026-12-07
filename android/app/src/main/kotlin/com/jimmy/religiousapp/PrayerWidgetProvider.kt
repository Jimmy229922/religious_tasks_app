package com.jimmy.religiousapp

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Locale

class PrayerWidgetProvider : HomeWidgetProvider() {
    companion object {
        const val ACTION_PRAYER_TICK = "com.jimmy.religiousapp.ACTION_PRAYER_WIDGET_TICK"
        private const val REQUEST_CODE_TICK = 9051
        private const val ONE_DAY_MS = 24L * 3600L * 1000L
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_PRAYER_TICK) {
            requestWidgetUpdate(context, PrayerWidgetProvider::class.java)
            return
        }
        super.onReceive(context, intent)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        requestWidgetUpdate(context, PrayerWidgetProvider::class.java, intArrayOf(appWidgetId))
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val now = System.currentTimeMillis()
        val fajrTs = widgetData.safeLong("fajr_ts")
        val dhuhrTs = widgetData.safeLong("dhuhr_ts")
        val asrTs = widgetData.safeLong("asr_ts")
        val maghribTs = widgetData.safeLong("maghrib_ts")
        val ishaTs = widgetData.safeLong("isha_ts")
        val tomorrowFajrTs = widgetData.safeLong("tomorrow_fajr_ts")

        val fajrTime = widgetData.getString("fajr_time", "--") ?: "--"
        val dhuhrTime = widgetData.getString("dhuhr_time", "--") ?: "--"
        val asrTime = widgetData.getString("asr_time", "--") ?: "--"
        val maghribTime = widgetData.getString("maghrib_time", "--") ?: "--"
        val ishaTime = widgetData.getString("isha_time", "--") ?: "--"
        val tomorrowFajrTime = widgetData.getString("tomorrow_fajr_time", fajrTime) ?: fajrTime

        data class NextPrayerInfo(
            val id: String,
            val name: String,
            val timeStr: String,
            val timestamp: Long
        )

        val resolvedNext: NextPrayerInfo = when {
            fajrTs > now -> NextPrayerInfo("fajr", "الفجر", fajrTime, fajrTs)
            dhuhrTs > now -> NextPrayerInfo("dhuhr", "الظهر", dhuhrTime, dhuhrTs)
            asrTs > now -> NextPrayerInfo("asr", "العصر", asrTime, asrTs)
            maghribTs > now -> NextPrayerInfo("maghrib", "المغرب", maghribTime, maghribTs)
            ishaTs > now -> NextPrayerInfo("isha", "العشاء", ishaTime, ishaTs)
            tomorrowFajrTs > now -> NextPrayerInfo("fajr", "الفجر", tomorrowFajrTime, tomorrowFajrTs)
            else -> {
                val fallbackTs = widgetData.safeLong("next_prayer_timestamp")
                NextPrayerInfo(
                    id = widgetData.getString("next_prayer_id", "") ?: "",
                    name = widgetData.getString("prayer_name", "--") ?: "--",
                    timeStr = widgetData.getString("prayer_time", "--:--") ?: "--:--",
                    timestamp = fallbackTs
                )
            }
        }

        if (resolvedNext.timestamp > now) {
            scheduleNextTick(context, resolvedNext.timestamp + 1500L)
        }

        val locationName = widgetData.getString("location_name", "تحديد الموقع...") ?: "تحديد الموقع..."
        val hijriDate = widgetData.getString("hijri_date", "--") ?: "--"
        val launchIntent = createLaunchWidgetIntent(context, "prayer", 9101)

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.prayer_widget)
            views.setOnClickPendingIntent(R.id.widget_root, launchIntent)

            val options = appWidgetManager.getAppWidgetOptions(widgetId)
            val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)

            val isUltraCompactH = minH in 1 until 105
            val isSpaciousH = minH >= 165
            val isNarrowW = minW in 1 until 215

            views.setViewVisibility(R.id.info_bar, if (isUltraCompactH) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.prayer_next_label, if (isUltraCompactH) View.GONE else View.VISIBLE)

            views.setTextViewTextSize(
                R.id.prayer_name,
                TypedValue.COMPLEX_UNIT_SP,
                when {
                    isUltraCompactH -> 16f
                    isSpaciousH -> 23f
                    else -> 19f
                }
            )
            views.setTextViewTextSize(
                R.id.remaining_time,
                TypedValue.COMPLEX_UNIT_SP,
                when {
                    isUltraCompactH -> 11.5f
                    isSpaciousH -> 14.5f
                    else -> 13f
                }
            )
            views.setTextViewTextSize(
                R.id.remaining_fallback,
                TypedValue.COMPLEX_UNIT_SP,
                if (isUltraCompactH) 11f else 12.5f
            )
            val gridLabelSize = if (isNarrowW || isUltraCompactH) 8.5f else if (isSpaciousH) 10.5f else 9.5f
            val gridTimeSize = if (isNarrowW || isUltraCompactH) 9f else if (isSpaciousH) 11f else 10f
            for (lblId in intArrayOf(R.id.fajr_label, R.id.dhuhr_label, R.id.asr_label, R.id.maghrib_label, R.id.isha_label)) {
                views.setTextViewTextSize(lblId, TypedValue.COMPLEX_UNIT_SP, gridLabelSize)
            }
            for (tId in intArrayOf(R.id.fajr_time, R.id.dhuhr_time, R.id.asr_time, R.id.maghrib_time, R.id.isha_time)) {
                views.setTextViewTextSize(tId, TypedValue.COMPLEX_UNIT_SP, gridTimeSize)
            }

            views.setTextViewText(R.id.location_name, locationName)
            views.setTextViewText(R.id.hijri_date, hijriDate)
            views.setTextViewText(R.id.prayer_name, resolvedNext.name)
            views.setTextViewText(R.id.prayer_time, resolvedNext.timeStr)

            val remainingMillis = resolvedNext.timestamp - now
            if (resolvedNext.timestamp > now && remainingMillis in 1..ONE_DAY_MS) {
                views.setViewVisibility(R.id.remaining_time, View.VISIBLE)
                views.setViewVisibility(R.id.remaining_fallback, View.GONE)
                views.setChronometerCountDown(R.id.remaining_time, true)
                views.setChronometer(
                    R.id.remaining_time,
                    SystemClock.elapsedRealtime() + remainingMillis,
                    "متبقي %s",
                    true
                )
            } else {
                views.setChronometer(R.id.remaining_time, SystemClock.elapsedRealtime(), null, false)
                views.setViewVisibility(R.id.remaining_time, View.GONE)
                views.setViewVisibility(R.id.remaining_fallback, View.VISIBLE)
                val fallbackText = if (remainingMillis > ONE_DAY_MS) {
                    val hrs = (remainingMillis / 3600000L).toInt()
                    val mins = ((remainingMillis % 3600000L) / 60000L).toInt()
                    "متبقي ${toArabicDigits(hrs)}س ${toArabicDigits(mins)}د"
                } else {
                    widgetData.getString("remaining_time", "افتح التطبيق للتحديث") ?: "افتح التطبيق للتحديث"
                }
                views.setTextViewText(R.id.remaining_fallback, fallbackText)
            }

            views.setTextViewText(R.id.fajr_time, fajrTime)
            views.setTextViewText(R.id.dhuhr_time, dhuhrTime)
            views.setTextViewText(R.id.asr_time, asrTime)
            views.setTextViewText(R.id.maghrib_time, maghribTime)
            views.setTextViewText(R.id.isha_time, ishaTime)

            val containers = listOf(
                "fajr" to R.id.fajr_container,
                "dhuhr" to R.id.dhuhr_container,
                "asr" to R.id.asr_container,
                "maghrib" to R.id.maghrib_container,
                "isha" to R.id.isha_container
            )
            val activeId = resolvedNext.id.lowercase(Locale.US)
            for ((key, viewId) in containers) {
                views.setInt(
                    viewId,
                    "setBackgroundResource",
                    if (key == activeId) R.drawable.widget_prayer_active_bg else 0
                )
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun scheduleNextTick(context: Context, triggerAtMillis: Long) {
        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val tickIntent = Intent(context, PrayerWidgetProvider::class.java).apply {
                action = ACTION_PRAYER_TICK
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val pendingIntent = PendingIntent.getBroadcast(context, REQUEST_CODE_TICK, tickIntent, flags)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        } catch (_: Exception) {
        }
    }
}

internal const val WIDGET_STATE_PREFS = "ReligiousWidgetState"

internal fun createLaunchWidgetIntent(
    context: Context,
    target: String,
    requestCode: Int
): PendingIntent {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_CLEAR_TOP or
            Intent.FLAG_ACTIVITY_SINGLE_TOP
        putExtra("widget_target", target)
    }
    return PendingIntent.getActivity(
        context,
        requestCode,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
}

internal fun SharedPreferences.safeLong(key: String, default: Long = 0L): Long {
    return try {
        getLong(key, default)
    } catch (_: ClassCastException) {
        try {
            getInt(key, default.toInt()).toLong()
        } catch (_: Exception) {
            default
        }
    }
}

internal fun SharedPreferences.safeInt(key: String, default: Int = 0): Int {
    return try {
        getInt(key, default)
    } catch (_: ClassCastException) {
        try {
            getLong(key, default.toLong()).toInt()
        } catch (_: Exception) {
            default
        }
    }
}

internal fun SharedPreferences.safeBool(key: String, default: Boolean = false): Boolean {
    return try {
        getBoolean(key, default)
    } catch (_: Exception) {
        default
    }
}

internal fun toArabicDigits(value: Int): String = toArabicDigits(value.toString())

internal fun toArabicDigits(value: String): String {
    val arabicDigits = charArrayOf('٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩')
    val sb = StringBuilder(value.length)
    for (ch in value) {
        if (ch in '0'..'9') {
            sb.append(arabicDigits[ch - '0'])
        } else {
            sb.append(ch)
        }
    }
    return sb.toString()
}

internal fun requestWidgetUpdate(
    context: Context,
    providerClass: Class<*>,
    widgetIds: IntArray? = null
) {
    val manager = AppWidgetManager.getInstance(context)
    val ids = widgetIds ?: manager.getAppWidgetIds(ComponentName(context, providerClass))
    if (ids.isEmpty()) return
    val updateIntent = Intent(context, providerClass).apply {
        action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
        putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
    }
    context.sendBroadcast(updateIntent)
}

internal fun refreshAllHomeWidgets(context: Context) {
    requestWidgetUpdate(context, PrayerWidgetProvider::class.java)
    requestWidgetUpdate(context, DhikrWidgetProvider::class.java)
    requestWidgetUpdate(context, VerseWidgetProvider::class.java)
    requestWidgetUpdate(context, QuranWidgetProvider::class.java)
}

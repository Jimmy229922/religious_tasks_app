package com.jimmy.religiousapp

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class DhikrWidgetProvider : HomeWidgetProvider() {
    companion object {
        const val ACTION_TASBEEH_INCREMENT = "com.jimmy.religiousapp.ACTION_TASBEEH_INCREMENT"
        const val KEY_TASBEEH_DATE = "widget_tasbeeh_date"
        const val KEY_TODAY_TASBEEH = "widget_today_tasbeeh"
        const val KEY_PENDING_TASBEEH = "widget_pending_tasbeeh"
        private const val REQUEST_CODE_TASBEEH = 9052
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_TASBEEH_INCREMENT) {
            val today = todayDateKey()
            val statePrefs = context.getSharedPreferences(WIDGET_STATE_PREFS, Context.MODE_PRIVATE)
            val savedDate = statePrefs.getString(KEY_TASBEEH_DATE, "") ?: ""
            val currentToday = if (savedDate == today) statePrefs.safeInt(KEY_TODAY_TASBEEH, 0) else 0
            val pending = if (savedDate == today) statePrefs.safeInt(KEY_PENDING_TASBEEH, 0) else 0
            statePrefs.edit()
                .putString(KEY_TASBEEH_DATE, today)
                .putInt(KEY_TODAY_TASBEEH, currentToday + 1)
                .putInt(KEY_PENDING_TASBEEH, pending + 1)
                .apply()
            requestWidgetUpdate(context, DhikrWidgetProvider::class.java)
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
        requestWidgetUpdate(context, DhikrWidgetProvider::class.java, intArrayOf(appWidgetId))
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val today = todayDateKey()
        val savedTasksDate = widgetData.getString("tasks_date_key", "") ?: ""
        val isSameDay = savedTasksDate.isEmpty() || savedTasksDate == today

        val total = widgetData.safeInt("total_tasks", 11)
        val completed = if (isSameDay) widgetData.safeInt("completed_tasks", 0) else 0
        val progress = if (total > 0) ((completed * 100) / total).coerceIn(0, 100) else 0
        val morningDone = if (isSameDay) widgetData.safeBool("morning_athkar_done", false) else false
        val eveningDone = if (isSameDay) widgetData.safeBool("evening_athkar_done", false) else false

        val statePrefs = context.getSharedPreferences(WIDGET_STATE_PREFS, Context.MODE_PRIVATE)
        val tasbeehDate = statePrefs.getString(KEY_TASBEEH_DATE, "") ?: ""
        val widgetTasbeehToday = if (tasbeehDate == today) statePrefs.safeInt(KEY_TODAY_TASBEEH, 0) else 0
        val appTotalDhikr = widgetData.safeInt("app_total_dhikr", 0)
        val pendingDelta = if (tasbeehDate == today) statePrefs.safeInt(KEY_PENDING_TASBEEH, 0) else 0
        val displayDhikrTotal = maxOf(widgetTasbeehToday, appTotalDhikr + pendingDelta)

        val status = when {
            !isSameDay -> "يوم جديد • استعن بالله وابدأ"
            progress >= 100 -> "تم إتمام ورد اليوم بحمد الله ✓"
            progress >= 60 -> "أوشكت على إتمام ورد اليوم"
            progress > 0 -> "بداية طيبة، واصل الذكر"
            else -> "استعن بالله وابدأ يومك بالذكر"
        }

        val morningMark = if (morningDone) "✓" else "○"
        val eveningMark = if (eveningDone) "✓" else "○"
        val subStatus = "التسبيح: ${toArabicDigits(displayDhikrTotal)} • الصباح $morningMark | المساء $eveningMark"

        val launchIntent = createLaunchWidgetIntent(context, "athkar", 9102)
        val tasbeehIntent = Intent(context, DhikrWidgetProvider::class.java).apply {
            action = ACTION_TASBEEH_INCREMENT
        }
        val tasbeehPendingIntent = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE_TASBEEH,
            tasbeehIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.dhikr_widget)
            views.setOnClickPendingIntent(R.id.widget_root, launchIntent)
            views.setOnClickPendingIntent(R.id.tasbeeh_button, tasbeehPendingIntent)

            val options = appWidgetManager.getAppWidgetOptions(widgetId)
            val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 180)
            val isCompactH = minH in 1 until 95
            val isNarrowW = minW in 1 until 170

            views.setViewVisibility(R.id.dhikr_sub_status, if (isCompactH) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.tasbeeh_button_label, if (isNarrowW) View.GONE else View.VISIBLE)
            views.setTextViewTextSize(
                R.id.dhikr_progress_text,
                TypedValue.COMPLEX_UNIT_SP,
                if (isCompactH) 18f else 21f
            )

            views.setTextViewText(
                R.id.dhikr_progress_text,
                "${toArabicDigits(completed)} / ${toArabicDigits(total)}"
            )
            views.setTextViewText(R.id.dhikr_status, status)
            views.setTextViewText(R.id.dhikr_sub_status, subStatus)
            views.setProgressBar(R.id.dhikr_progress_bar, 100, progress, false)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun todayDateKey(): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
}

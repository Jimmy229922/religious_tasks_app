package com.jimmy.religiousapp

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class QuranWidgetProvider : HomeWidgetProvider() {
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        requestWidgetUpdate(context, QuranWidgetProvider::class.java, intArrayOf(appWidgetId))
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val rawSurah = widgetData.getString("quran_surah_name", null)
            ?: widgetData.getString("last_surah", "الفاتحة")
            ?: "الفاتحة"
        val surahDisplay = if (rawSurah.startsWith("سورة ")) rawSurah else "سورة $rawSurah"

        val page = widgetData.safeInt("quran_page", 1).coerceIn(1, 604)
        val ayah = widgetData.safeInt("quran_ayah", 0)
        val isKhatmah = widgetData.safeBool("quran_is_khatmah", false)
        val goalPage = widgetData.safeInt("quran_khatmah_goal_page", 0)
        val percent = ((page * 100) / 604).coerceIn(0, 100)

        val badgeTitle = if (isKhatmah) "ورد الختمة" else "الورد القرآني"
        val pagePill = "ص ${toArabicDigits(page)} / ٦٠٤"
        val subtitle = when {
            isKhatmah && goalPage > 0 && page >= goalPage ->
                "أتممت هدف اليوم ✓ (${toArabicDigits(percent)}٪)"
            isKhatmah && goalPage > 0 ->
                "هدف اليوم: ص ${toArabicDigits(goalPage)} • (${toArabicDigits(percent)}٪)"
            ayah > 0 ->
                "آية ${toArabicDigits(ayah)} • التقدم ${toArabicDigits(percent)}٪"
            else ->
                "صفحة ${toArabicDigits(page)} من ٦٠٤ • ${toArabicDigits(percent)}٪"
        }

        val launchIntent = createLaunchWidgetIntent(context, "quran_wird", 9104)

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.quran_widget)
            views.setOnClickPendingIntent(R.id.widget_root, launchIntent)

            val options = appWidgetManager.getAppWidgetOptions(widgetId)
            val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 95)
            val isCompactH = minH in 1 until 88

            views.setViewVisibility(R.id.quran_progress_bar, if (isCompactH) View.GONE else View.VISIBLE)
            views.setTextViewTextSize(
                R.id.last_surah_text,
                TypedValue.COMPLEX_UNIT_SP,
                if (isCompactH) 15.5f else 18f
            )

            views.setTextViewText(R.id.quran_widget_badge, badgeTitle)
            views.setTextViewText(R.id.quran_page_pill, pagePill)
            views.setTextViewText(R.id.last_surah_text, surahDisplay)
            views.setTextViewText(R.id.last_ayah_text, subtitle)
            views.setProgressBar(R.id.quran_progress_bar, 604, page, false)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

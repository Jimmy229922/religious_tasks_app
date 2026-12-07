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
import java.util.Calendar

class VerseWidgetProvider : HomeWidgetProvider() {
    companion object {
        const val ACTION_REFRESH_VERSE = "com.jimmy.religiousapp.ACTION_REFRESH_VERSE"
        private const val KEY_VERSE_INDEX = "widget_verse_index"
        private const val KEY_USE_CURATED = "widget_use_curated"
        private const val REQUEST_CODE_REFRESH = 9053

        private val CURATED_VERSES: List<Pair<String, String>> = listOf(
            "فَاذْكُرُونِي أَذْكُرْكُمْ وَاشْكُرُوا لِي وَلَا تَكْفُرُونِ" to "سورة البقرة • ١٥٢",
            "أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ" to "سورة الرعد • ٢٨",
            "وَمَن يَتَّقِ اللَّهَ يَجْعَل لَّهُ مَخْرَجًا" to "سورة الطلاق • ٢",
            "فَإِنَّ مَعَ الْعُسْرِ يُسْرًا ۝ إِنَّ مَعَ الْعُسْرِ يُسْرًا" to "سورة الشرح • ٥-٦",
            "وَقُل رَّبِّ زِدْنِي عِلْمًا" to "سورة طه • ١١٤",
            "لَا يُكَلِّفُ اللَّهُ نَفْسًا إِلَّا وُسْعَهَا" to "سورة البقرة • ٢٨٦",
            "وَاصْبِرْ لِحُكْمِ رَبِّكَ فَإِنَّكَ بِأَعْيُنِنَا" to "سورة الطور • ٤٨",
            "إِنَّ اللَّهَ مَعَ الصَّابِرِينَ" to "سورة البقرة • ١٥٣",
            "أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ" to "حديث شريف",
            "مَنْ لَزِمَ الِاسْتِغْفَارَ جَعَلَ اللَّهُ لَهُ مِنْ كُلِّ هَمٍّ فَرَجًا" to "حكمة نبوية",
            "رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً" to "سورة البقرة • ٢٠١",
            "وَتَوَكَّلْ عَلَى الْحَيِّ الَّذِي لَا يَمُوتُ" to "سورة الفرقان • ٥٨"
        )
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_REFRESH_VERSE) {
            val statePrefs = context.getSharedPreferences(WIDGET_STATE_PREFS, Context.MODE_PRIVATE)
            val nextIdx = (statePrefs.safeInt(KEY_VERSE_INDEX, 0) + 1) % CURATED_VERSES.size
            statePrefs.edit()
                .putInt(KEY_VERSE_INDEX, nextIdx)
                .putBoolean(KEY_USE_CURATED, true)
                .apply()
            requestWidgetUpdate(context, VerseWidgetProvider::class.java)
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
        requestWidgetUpdate(context, VerseWidgetProvider::class.java, intArrayOf(appWidgetId))
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val statePrefs = context.getSharedPreferences(WIDGET_STATE_PREFS, Context.MODE_PRIVATE)
        val appText = widgetData.getString("verse_text", null)
        val appSource = widgetData.getString("verse_source", null)
        val lastAppText = statePrefs.getString("last_app_verse_text", null)
        var useCurated = statePrefs.safeBool(KEY_USE_CURATED, false)
        if (!appText.isNullOrBlank() && appText != lastAppText) {
            useCurated = false
            statePrefs.edit()
                .putString("last_app_verse_text", appText)
                .putBoolean(KEY_USE_CURATED, false)
                .apply()
        }

        val daySeed = Calendar.getInstance().get(Calendar.DAY_OF_YEAR)
        val savedIdx = statePrefs.safeInt(KEY_VERSE_INDEX, daySeed % CURATED_VERSES.size)

        val (displayText, displaySource) = if (!useCurated && !appText.isNullOrBlank()) {
            appText to (if (appSource.isNullOrBlank()) "حكمة اليوم" else appSource)
        } else {
            CURATED_VERSES[(savedIdx.coerceAtLeast(0)) % CURATED_VERSES.size]
        }

        val launchIntent = createLaunchWidgetIntent(context, "verse", 9103)
        val refreshIntent = Intent(context, VerseWidgetProvider::class.java).apply {
            action = ACTION_REFRESH_VERSE
        }
        val refreshPending = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE_REFRESH,
            refreshIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.verse_widget)
            views.setOnClickPendingIntent(R.id.widget_root, launchIntent)
            views.setOnClickPendingIntent(R.id.verse_refresh_button, refreshPending)

            val options = appWidgetManager.getAppWidgetOptions(widgetId)
            val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 95)
            val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 220)

            val isCompactH = minH in 1 until 90
            val isSpaciousH = minH >= 155

            views.setInt(
                R.id.verse_text,
                "setMaxLines",
                when {
                    isCompactH -> 2
                    isSpaciousH -> 5
                    else -> 3
                }
            )
            views.setTextViewTextSize(
                R.id.verse_text,
                TypedValue.COMPLEX_UNIT_SP,
                when {
                    isCompactH || (minW in 1 until 170) -> 12.5f
                    isSpaciousH -> 16f
                    else -> 14f
                }
            )
            views.setViewVisibility(R.id.verse_footer, if (isCompactH) View.GONE else View.VISIBLE)

            views.setTextViewText(R.id.verse_text, displayText)
            views.setTextViewText(R.id.verse_source, displaySource)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

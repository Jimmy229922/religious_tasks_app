package com.jimmy.religiousapp

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.app.Activity
import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.OvershootInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import kotlin.math.abs
import kotlin.random.Random

object NativeOverlayController {
    const val MODE_DHIKR = "DHIKR"
    const val MODE_MORNING = "ATHKAR_MORNING"
    const val MODE_EVENING = "ATHKAR_EVENING"
    const val MODE_SURAH_MULK = "SURAH_MULK"
    const val MODE_RADIO = "RADIO_MODE"
    const val MODE_GARDEN = "GARDEN_MODE"

    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val HOME_WIDGET_PREFS = "HomeWidgetPreferences"
    private const val GARDEN_STATE_PREFS = "garden_overlay_state"
    private const val KEY_ACTIVE_MODE = "flutter.active_overlay_mode_v1"
    private const val KEY_ACTIVE_DHIKR_TEXT = "flutter.active_overlay_dhikr_text_v1"
    private const val KEY_ACTIVE_SEQ = "flutter.active_overlay_seq_v1"
    private const val KEY_CUSTOM_DHIKRS = "flutter.user_custom_dhikrs_v1"
    private const val KEY_LAST_DHIKR_SHOWN_MS = "flutter.last_floating_dhikr_shown_ms_v1"
    private const val KEY_DHIKR_CYCLE_START_MS = "flutter.dhikr_cycle_start_time"
    private const val KEY_NATIVE_QUEUE = "native_dhikr_shuffle_queue_v1"
    private const val KEY_NATIVE_LAST_PICKED = "native_dhikr_last_picked_v1"

    private val defaultDhikrPhrases = listOf(
        "سُبْحَانَ اللَّهِ",
        "الْحَمْدُ لِلَّهِ",
        "اللَّهُ أَكْبَرُ",
        "لَا إِلَٰهَ إِلَّا اللَّهُ",
        "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ",
        "سُبْحَانَ اللَّهِ الْعَظِيمِ",
        "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ",
        "أَسْتَغْفِرُ اللَّهَ",
        "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ",
        "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ",
        "لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
        "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَٰهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ",
        "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ",
        "لَا إِلَٰهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ",
        "حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ",
        "اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي",
        "رَضِيتُ بِاللَّهِ رَبًّا وَبِالْإِسْلَامِ دِينًا وَبِمُحَمَّدٍ نَبِيًّا",
        "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ",
        "اللَّهُمَّ بَارِكْ لِي فِي وَقْتِي وَعَمَلِي وَرِزْقِي",
        "رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ وَلِلْمُؤْمِنِينَ وَالْمُؤْمِنَاتِ",
        "اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى",
        "الْحَمْدُ لِلَّهِ عَلَى كُلِّ حَالٍ وَنَعُوذُ بِاللَّهِ مِنْ حَالِ أَهْلِ النَّارِ",
        "اللَّهُمَّ ارْزُقْنِي حُبَّكَ وَحُبَّ مَنْ يَنْفَعُنِي حُبُّهُ عِنْدَكَ",
        "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ",
        "سُبْحَانَ اللَّهِ عَدَدَ مَا خَلَقَ، سُبْحَانَ اللَّهِ مِلْءَ مَا خَلَقَ",
        "اللَّهُمَّ اجْعَلْنَا مِنَ الذَّاكِرِينَ اللَّهَ كَثِيرًا وَالذَّاكِرَاتِ",
        "اللَّهُمَّ آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ",
        "رَبَّنَا لَا تُزِغْ قُلُوبَنَا بَعْدَ إِذْ هَدَيْتَنَا وَهَبْ لَنَا مِنْ لَدُنْكَ رَحْمَةً",
        "رَبِّ اشْرَحْ لِي صَدْرِي وَيَسِّرْ لِي أَمْرِي",
        "اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ وَالْعَجْزِ وَالْكَسَلِ",
        "اللَّهُمَّ اغْفِرْ لِي ذَنْبِي كُلَّهُ، دِقَّهُ وَجِلَّهُ، أَوَّلَهُ وَآخِرَهُ",
        "اللَّهُمَّ اهْدِنِي وَسَدِّدْنِي وَثَبِّتْ قَلْبِي عَلَى دِينِكَ",
        "أَسْتَغْفِرُ اللَّهَ الَّذِي لَا إِلَهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ وَأَتُوبُ إِلَيْهِ",
        "سُبْحَانَ اللَّهِ وبِحَمْدِهِ عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ",
        "اللَّهُمَّ اجْعَلِ الْقُرْآنَ رَبِيعَ قُلُوبِنَا وَنُورَ صُدُورِنَا",
        "رَبِّ أَوْزِعْنِي أَنْ أَشْكُرَ نِعْمَتَكَ الَّتِي أَنْعَمْتَ عَلَيَّ وَعَلَى وَالِدَيَّ",
        "اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ، وَأَغْنِنِي بِفَضْلِكَ عَمَّنْ سِوَاكَ",
        "اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وَعَمَلًا مُتَقَبَّلًا",
        "يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَى دِينِكَ",
        "رَبَّنَا تَقَبَّلْ مِنَّا إِنَّكَ أَنْتَ السَّمِيعُ الْعَلِيمُ",
        "سُبْحَانَ رَبِّكَ رَبِّ الْعِزَّةِ عَمَّا يَصِفُونَ، وَسَلَامٌ عَلَى الْمُرْسَلِينَ",
        "اللَّهُمَّ أَلْهِمْنِي رُشْدِي وَأَعِذْنِي مِنْ شَرِّ نَفْسِي",
        "اللَّهُمَّ اجْعَلْ خَيْرَ أَيَّامِي يَوْمَ أَلْقَاكَ",
        "اللَّهُمَّ ارزُقْنَا حُسْنَ الْخَاتِمَةِ وَطِيبَ الْأَثَرِ",
        "الْحَمْدُ لِلَّهِ حَمْدًا كَثِيرًا طَيِّبًا مُبَارَكًا فِيهِ"
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    var onGardenOverlayVisibilityChanged: ((Boolean) -> Unit)? = null
    var onGardenOverlayTapRecorded: (() -> Unit)? = null
    private var activeRootView: View? = null
    private var activeMode: String? = null
    private var activeAnimator: Animator? = null
    private var autoDismissRunnable: Runnable? = null
    private var gardenFeedbackRunnable: Runnable? = null
    private var gardenCooldownAnimator: ValueAnimator? = null
    private var gardenSnapAnimator: ValueAnimator? = null
    private var refreshGardenViewsOnMain: (() -> Unit)? = null
    private var isDismissing: Boolean = false
    private var lastGardenTapMs: Long = 0L
    private val gardenRapidViolationsMs = ArrayList<Long>()

    private data class GardenDhikrMeta(
        val key: String,
        val emoji: String,
        val shortTitle: String,
        val phrase: String,
        val defaultTarget: Int,
        val defaultCooldownMs: Int
    )

    private val gardenDhikrList = listOf(
        GardenDhikrMeta(
            key = "palm",
            emoji = "🌴",
            shortTitle = "نخلة في البستان",
            phrase = "سُبْحَانَ اللَّهِ الْعَظِيمِ وَبِحَمْدِهِ",
            defaultTarget = 60,
            defaultCooldownMs = 1200
        ),
        GardenDhikrMeta(
            key = "tree",
            emoji = "🌳",
            shortTitle = "غراس الجنة",
            phrase = "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ",
            defaultTarget = 50,
            defaultCooldownMs = 2000
        ),
        GardenDhikrMeta(
            key = "salawat",
            emoji = "🌸",
            shortTitle = "ورود الصلاة على النبي ﷺ",
            phrase = "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ ﷺ",
            defaultTarget = 80,
            defaultCooldownMs = 2000
        ),
        GardenDhikrMeta(
            key = "treasure",
            emoji = "💎",
            shortTitle = "كنز الحوقلة",
            phrase = "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ",
            defaultTarget = 40,
            defaultCooldownMs = 1300
        ),
        GardenDhikrMeta(
            key = "ikhlas",
            emoji = "🏰",
            shortTitle = "قصر سورة الإخلاص",
            phrase = "قُلْ هُوَ اللَّهُ أَحَدٌ ﴿١﴾ اللَّهُ الصَّمَدُ ﴿٢﴾ لَمْ يَلِدْ وَلَمْ يُولَدْ ﴿٣﴾ وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ ﴿٤﴾",
            defaultTarget = 25,
            defaultCooldownMs = 4500
        )
    )

    fun canDrawOverlays(context: Context): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)
    }

    fun requestOverlayPermission(activity: Activity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:${activity.packageName}")
            )
            activity.startActivity(intent)
        } catch (_: Exception) {}
    }

    fun isActive(modeFilter: String? = null): Boolean {
        val attached = activeRootView != null
        if (!attached) return false
        return modeFilter == null || activeMode == modeFilter
    }

    fun showDhikrOverlay(context: Context, explicitText: String? = null): Boolean {
        val appContext = context.applicationContext
        if (!canDrawOverlays(appContext)) return false
        val fromAutoTrigger = explicitText.isNullOrBlank()
        val phrase = if (!fromAutoTrigger) {
            explicitText!!.trim()
        } else {
            drawNextDhikrPhrase(appContext)
        }
        if (phrase.isEmpty()) return false

        val showAction = {
            if (fromAutoTrigger && isAthkarBubbleCurrentlyVisible()) {
                // Keep daily morning/evening/Mulk bubble visible without replacing it.
            } else {
                attachDhikrViewOnMain(appContext, phrase)
            }
        }

        return if (Looper.myLooper() == Looper.getMainLooper()) {
            if (fromAutoTrigger && isAthkarBubbleCurrentlyVisible()) {
                false
            } else {
                attachDhikrViewOnMain(appContext, phrase)
            }
        } else {
            mainHandler.post { showAction() }
            true
        }
    }

    fun showAthkarBubble(context: Context, mode: String): Boolean {
        val appContext = context.applicationContext
        if (!canDrawOverlays(appContext)) return false
        if (mode != MODE_MORNING && mode != MODE_EVENING && mode != MODE_SURAH_MULK) {
            return false
        }
        return if (Looper.myLooper() == Looper.getMainLooper()) {
            attachAthkarBubbleOnMain(appContext, mode)
        } else {
            mainHandler.post { attachAthkarBubbleOnMain(appContext, mode) }
            true
        }
    }

    fun showRadioOverlay(context: Context): Boolean {
        val appContext = context.applicationContext
        if (!canDrawOverlays(appContext)) return false
        return if (Looper.myLooper() == Looper.getMainLooper()) {
            if (activeRootView != null && activeMode == MODE_RADIO) {
                true
            } else {
                attachRadioOverlayOnMain(appContext)
            }
        } else {
            mainHandler.post {
                if (!(activeRootView != null && activeMode == MODE_RADIO)) {
                    attachRadioOverlayOnMain(appContext)
                }
            }
            true
        }
    }

    fun showGardenBubble(context: Context, snapshot: Map<String, Any?>? = null): Boolean {
        val appContext = context.applicationContext
        if (!canDrawOverlays(appContext)) return false
        if (snapshot != null) {
            applyGardenSnapshotToPrefs(appContext, snapshot)
        }
        return if (Looper.myLooper() == Looper.getMainLooper()) {
            if (activeRootView != null && activeMode == MODE_GARDEN) {
                refreshGardenViewsOnMain?.invoke()
                true
            } else {
                attachGardenBubbleOnMain(appContext)
            }
        } else {
            mainHandler.post {
                if (activeRootView != null && activeMode == MODE_GARDEN) {
                    refreshGardenViewsOnMain?.invoke()
                } else {
                    attachGardenBubbleOnMain(appContext)
                }
            }
            true
        }
    }

    fun syncGardenSnapshot(context: Context, snapshot: Map<String, Any?>) {
        val appContext = context.applicationContext
        applyGardenSnapshotToPrefs(appContext, snapshot)
        if (Looper.myLooper() == Looper.getMainLooper()) {
            if (activeMode == MODE_GARDEN) {
                refreshGardenViewsOnMain?.invoke()
            }
        } else {
            mainHandler.post {
                if (activeMode == MODE_GARDEN) {
                    refreshGardenViewsOnMain?.invoke()
                }
            }
        }
    }

    fun consumeGardenDelta(context: Context): Map<String, Any?> {
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(GARDEN_STATE_PREFS, Context.MODE_PRIVATE)
        val ownerUid = prefs.getString("owner_uid", "") ?: ""
        val pPalm = prefs.getInt("pending_palm", 0)
        val pTree = prefs.getInt("pending_tree", 0)
        val pSalawat = prefs.getInt("pending_salawat", 0)
        val pTreasure = prefs.getInt("pending_treasure", 0)
        val pIkhlas = prefs.getInt("pending_ikhlas", 0)
        val banTriggered = prefs.getBoolean("pending_ban_triggered", false)
        val banReason = prefs.getString("pending_ban_reason", "") ?: ""

        val hasAny = pPalm > 0 || pTree > 0 || pSalawat > 0 || pTreasure > 0 || pIkhlas > 0 || banTriggered
        if (hasAny) {
            val totalIkhlas = prefs.getInt("ikhlas_remainder", 0) + pIkhlas
            val addedPalaces = totalIkhlas / 10
            val editor = prefs.edit()
                .putInt("pending_palm", 0)
                .putInt("pending_tree", 0)
                .putInt("pending_salawat", 0)
                .putInt("pending_treasure", 0)
                .putInt("pending_ikhlas", 0)
                .putBoolean("pending_ban_triggered", false)
                .putString("pending_ban_reason", "")
                .putInt("current_palm", prefs.getInt("current_palm", 0) + pPalm)
                .putInt("current_tree", prefs.getInt("current_tree", 0) + pTree)
                .putInt("current_salawat", prefs.getInt("current_salawat", 0) + pSalawat)
                .putInt("current_treasure", prefs.getInt("current_treasure", 0) + pTreasure)
                .putInt("current_ikhlas", prefs.getInt("current_ikhlas", 0) + addedPalaces)
                .putInt("ikhlas_remainder", totalIkhlas % 10)
                .putInt("palaces_count", prefs.getInt("palaces_count", 0) + addedPalaces)
            editor.commit()
        }

        return mapOf(
            "ownerUid" to ownerUid,
            "selectedType" to (prefs.getString("selected_type", "palm") ?: "palm"),
            "palm" to pPalm,
            "tree" to pTree,
            "salawat" to pSalawat,
            "treasure" to pTreasure,
            "ikhlas" to pIkhlas,
            "banTriggered" to banTriggered,
            "banReason" to banReason
        )
    }

    private fun applyGardenSnapshotToPrefs(appContext: Context, snapshot: Map<String, Any?>) {
        val prefs = appContext.getSharedPreferences(GARDEN_STATE_PREFS, Context.MODE_PRIVATE)
        val existingOwner = prefs.getString("owner_uid", "") ?: ""
        val incomingOwner = (snapshot["ownerUid"] as? String)?.trim() ?: existingOwner
        val ownerChanged = existingOwner.isNotEmpty() && incomingOwner != existingOwner

        val editor = prefs.edit()
        if (ownerChanged) {
            editor
                .putInt("pending_palm", 0)
                .putInt("pending_tree", 0)
                .putInt("pending_salawat", 0)
                .putInt("pending_treasure", 0)
                .putInt("pending_ikhlas", 0)
                .putBoolean("pending_ban_triggered", false)
                .putString("pending_ban_reason", "")
            gardenRapidViolationsMs.clear()
            lastGardenTapMs = 0L
        }
        editor.putString("owner_uid", incomingOwner)

        val selectedType = (snapshot["selectedType"] as? String)?.trim()
        if (!selectedType.isNullOrEmpty() && gardenDhikrList.any { it.key == selectedType }) {
            editor.putString("selected_type", selectedType)
        }
        (snapshot["realmNumber"] as? Number)?.toInt()?.let {
            editor.putInt("realm_number", it.coerceAtLeast(1))
        }
        (snapshot["ikhlasRemainder"] as? Number)?.toInt()?.let {
            editor.putInt("ikhlas_remainder", it.coerceIn(0, 9))
        }
        (snapshot["palacesCount"] as? Number)?.toInt()?.let {
            editor.putInt("palaces_count", it.coerceAtLeast(0))
        }
        (snapshot["spamMaxRapidTaps"] as? Number)?.toInt()?.let {
            editor.putInt("spam_max_rapid_taps", it.coerceAtLeast(2))
        }
        (snapshot["spamBanMinutes"] as? Number)?.toInt()?.let {
            editor.putInt("spam_ban_minutes", it.coerceAtLeast(1))
        }
        (snapshot["banUntilMs"] as? Number)?.toLong()?.let {
            editor.putLong("ban_until_ms", it.coerceAtLeast(0L))
        }
        (snapshot["banIsPerm"] as? Boolean)?.let {
            editor.putBoolean("ban_is_perm", it)
        }
        (snapshot["banStage"] as? Number)?.toInt()?.let {
            editor.putInt("ban_stage", it.coerceAtLeast(0))
        }
        (snapshot["banDurationMins"] as? Number)?.toInt()?.let {
            editor.putInt("ban_duration_mins", it.coerceAtLeast(0))
        }

        val currentMap = snapshot["currentCounts"] as? Map<*, *>
        val targetMap = snapshot["targetCounts"] as? Map<*, *>
        val cooldownMap = snapshot["cooldownsMs"] as? Map<*, *>
        for (meta in gardenDhikrList) {
            (currentMap?.get(meta.key) as? Number)?.toInt()?.let {
                editor.putInt("current_${meta.key}", it.coerceAtLeast(0))
            }
            (targetMap?.get(meta.key) as? Number)?.toInt()?.let {
                editor.putInt("target_${meta.key}", it.coerceAtLeast(1))
            }
            (cooldownMap?.get(meta.key) as? Number)?.toInt()?.let {
                editor.putInt("cooldown_${meta.key}", it.coerceAtLeast(400))
            }
        }
        editor.apply()
    }

    fun closeOverlay(context: Context, modeFilter: String? = null) {
        val appContext = context.applicationContext
        val closeAction = {
            if (modeFilter == null || activeMode == modeFilter) {
                removeActiveViewImmediate(appContext, clearModeKey = true)
            }
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            closeAction()
        } else {
            mainHandler.post { closeAction() }
        }
    }

    private fun isAthkarBubbleCurrentlyVisible(): Boolean {
        return activeRootView != null &&
            (activeMode == MODE_MORNING ||
                activeMode == MODE_EVENING ||
                activeMode == MODE_SURAH_MULK ||
                activeMode == MODE_GARDEN)
    }

    private fun attachDhikrViewOnMain(appContext: Context, phrase: String): Boolean {
        return try {
            removeActiveViewImmediate(appContext, clearModeKey = false)
            val wm = appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                ?: return false

            val nowMs = System.currentTimeMillis()
            appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY_ACTIVE_MODE, MODE_DHIKR)
                .putString(KEY_ACTIVE_DHIKR_TEXT, phrase)
                .putLong(KEY_ACTIVE_SEQ, nowMs)
                .putLong(KEY_LAST_DHIKR_SHOWN_MS, nowMs)
                .putLong(KEY_DHIKR_CYCLE_START_MS, nowMs)
                .apply()

            val container = FrameLayout(appContext).apply {
                clipToPadding = false
                clipChildren = false
            }

            val cardBg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                setColor(Color.WHITE)
                setStroke(dp(appContext, 2f), Color.parseColor("#D4AF37"))
                val leftR = dp(appContext, 22f).toFloat()
                val rightR = dp(appContext, 4f).toFloat()
                cornerRadii = floatArrayOf(leftR, leftR, rightR, rightR, rightR, rightR, leftR, leftR)
            }

            val textView = TextView(appContext).apply {
                text = phrase
                maxLines = 3
                ellipsize = TextUtils.TruncateAt.END
                setTextColor(Color.parseColor("#0F2922"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 15.5f)
                typeface = Typeface.DEFAULT_BOLD
                setLineSpacing(0f, 1.25f)
                gravity = Gravity.RIGHT
                textDirection = View.TEXT_DIRECTION_RTL
                maxWidth = dp(appContext, 310f)
                setPadding(dp(appContext, 16f), dp(appContext, 11f), dp(appContext, 16f), dp(appContext, 11f))
                background = cardBg
                elevation = dp(appContext, 6f).toFloat()
            }

            val cardParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP or Gravity.RIGHT
            ).apply {
                topMargin = dp(appContext, 6f)
                leftMargin = dp(appContext, 16f)
                bottomMargin = dp(appContext, 8f)
            }
            container.addView(textView, cardParams)

            val slideDistance = dp(appContext, 340f)

            val layoutParams = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.RIGHT
                x = -slideDistance
                y = getStatusBarOffsetPx(appContext)
            }

            wm.addView(container, layoutParams)
            activeRootView = container
            activeMode = MODE_DHIKR
            isDismissing = false

            val dismissAction = {
                dismissDhikrWithSlide(appContext, wm, container, layoutParams, slideDistance)
            }
            textView.setOnClickListener { dismissAction() }
            container.setOnClickListener { dismissAction() }

            activeAnimator = ValueAnimator.ofInt(-slideDistance, 0).apply {
                duration = 340L
                interpolator = DecelerateInterpolator(2.0f)
                addUpdateListener { anim ->
                    if (activeRootView === container && !isDismissing) {
                        layoutParams.x = anim.animatedValue as Int
                        try {
                            wm.updateViewLayout(container, layoutParams)
                        } catch (_: Exception) {}
                    }
                }
                start()
            }

            val timer = Runnable { dismissAction() }
            autoDismissRunnable = timer
            mainHandler.postDelayed(timer, 10_000L)
            true
        } catch (e: Exception) {
            NativeCrashRecorder.recordNonFatal(appContext, "NativeOverlay.attachDhikr", e)
            removeActiveViewImmediate(appContext, clearModeKey = false)
            false
        }
    }

    private fun dismissDhikrWithSlide(
        appContext: Context,
        wm: WindowManager,
        container: View,
        layoutParams: WindowManager.LayoutParams,
        slideDistance: Int
    ) {
        if (activeRootView !== container || isDismissing) return
        isDismissing = true
        autoDismissRunnable?.let { mainHandler.removeCallbacks(it) }
        autoDismissRunnable = null
        activeAnimator?.cancel()

        activeAnimator = ValueAnimator.ofInt(layoutParams.x, -slideDistance).apply {
            duration = 160L
            addUpdateListener { anim ->
                if (activeRootView === container) {
                    layoutParams.x = anim.animatedValue as Int
                    try {
                        wm.updateViewLayout(container, layoutParams)
                    } catch (_: Exception) {}
                }
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (activeRootView === container) {
                        removeActiveViewImmediate(appContext, clearModeKey = true)
                    }
                }
            })
            start()
        }
    }

    private fun attachAthkarBubbleOnMain(appContext: Context, mode: String): Boolean {
        return try {
            removeActiveViewImmediate(appContext, clearModeKey = false)
            val wm = appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                ?: return false

            appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY_ACTIVE_MODE, mode)
                .putLong(KEY_ACTIVE_SEQ, System.currentTimeMillis())
                .apply()

            val isMorning = mode == MODE_MORNING
            val isMulk = mode == MODE_SURAH_MULK
            val colors = when {
                isMulk -> intArrayOf(Color.parseColor("#10B981"), Color.parseColor("#065F46"), Color.parseColor("#022C22"))
                isMorning -> intArrayOf(Color.parseColor("#FEF08A"), Color.parseColor("#D4AF37"), Color.parseColor("#926912"))
                else -> intArrayOf(Color.parseColor("#1D4ED8"), Color.parseColor("#0F2C59"), Color.parseColor("#061630"))
            }
            val borderColor = if (isMorning) Color.parseColor("#BFFFFFFB") else Color.parseColor("#CCFDE68A")
            val textColor = if (isMorning) Color.parseColor("#2B1B04") else Color.parseColor("#FDE68A")
            val labelText = when {
                isMulk -> "سورة\nالملك"
                isMorning -> "أذكار\nالصباح"
                else -> "أذكار\nالمساء"
            }

            val root = LinearLayout(appContext).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_HORIZONTAL
                clipChildren = false
                clipToPadding = false
                setPadding(dp(appContext, 6f), dp(appContext, 4f), dp(appContext, 6f), dp(appContext, 6f))
            }

            val orbSize = dp(appContext, 52f)
            val orbBg = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, colors).apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(appContext, 1.4f), borderColor)
            }
            val orbView = TextView(appContext).apply {
                text = labelText
                setTextColor(textColor)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.DEFAULT_BOLD
                setLineSpacing(0f, 1.05f)
                gravity = Gravity.CENTER
                textDirection = View.TEXT_DIRECTION_RTL
                background = orbBg
                elevation = dp(appContext, 6f).toFloat()
            }
            root.addView(orbView, LinearLayout.LayoutParams(orbSize, orbSize))

            val closeSize = dp(appContext, 22f)
            val closeBg = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#B8991B1B"))
                setStroke(dp(appContext, 1f), Color.parseColor("#59FFFFFF"))
            }
            val closeView = TextView(appContext).apply {
                text = "✕"
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                background = closeBg
                elevation = dp(appContext, 4f).toFloat()
            }
            val closeParams = LinearLayout.LayoutParams(closeSize, closeSize).apply {
                topMargin = dp(appContext, 5f)
            }
            root.addView(closeView, closeParams)

            val layoutParams = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.RIGHT
                x = dp(appContext, 8f)
                y = getStatusBarOffsetPx(appContext)
            }

            closeView.setOnClickListener {
                removeActiveViewImmediate(appContext, clearModeKey = true)
            }

            attachDraggableBehavior(
                appContext = appContext,
                touchTarget = orbView,
                rootView = root,
                wm = wm,
                params = layoutParams,
                invertHorizontalFromRight = true,
                onTap = {
                    val target = when (mode) {
                        MODE_SURAH_MULK -> "surah_mulk"
                        MODE_EVENING -> "athkar_evening"
                        else -> "athkar_morning"
                    }
                    val reqCode = when (mode) {
                        MODE_SURAH_MULK -> 9073
                        MODE_EVENING -> 9072
                        else -> 9071
                    }
                    appContext.getSharedPreferences(HOME_WIDGET_PREFS, Context.MODE_PRIVATE).edit()
                        .putString("athkar_overlay_launch_mode", mode)
                        .apply()
                    removeActiveViewImmediate(appContext, clearModeKey = true)
                    launchAppTarget(appContext, target, reqCode)
                }
            )

            wm.addView(root, layoutParams)
            activeRootView = root
            activeMode = mode
            isDismissing = false
            true
        } catch (e: Exception) {
            NativeCrashRecorder.recordNonFatal(appContext, "NativeOverlay.attachBubble", e)
            removeActiveViewImmediate(appContext, clearModeKey = false)
            false
        }
    }

    private fun attachRadioOverlayOnMain(appContext: Context): Boolean {
        return try {
            removeActiveViewImmediate(appContext, clearModeKey = false)
            val wm = appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                ?: return false

            val sizePx = dp(appContext, 68f)
            val circleBg = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.parseColor("#00C853"), Color.parseColor("#1B5E20"))
            ).apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(appContext, 1.5f), Color.parseColor("#66FFFFFF"))
            }

            val iconView = RadioIconView(appContext).apply {
                background = circleBg
                elevation = dp(appContext, 6f).toFloat()
            }

            val layoutParams = WindowManager.LayoutParams(
                sizePx,
                sizePx,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.CENTER_VERTICAL or Gravity.RIGHT
                x = dp(appContext, 8f)
                y = 0
            }

            attachDraggableBehavior(
                appContext = appContext,
                touchTarget = iconView,
                rootView = iconView,
                wm = wm,
                params = layoutParams,
                invertHorizontalFromRight = true,
                onTap = {
                    val launchIntent = Intent(appContext, MainActivity::class.java).apply {
                        addFlags(
                            Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                                Intent.FLAG_ACTIVITY_NEW_TASK or
                                Intent.FLAG_ACTIVITY_SINGLE_TOP
                        )
                    }
                    try {
                        appContext.startActivity(launchIntent)
                    } catch (_: Exception) {}
                }
            )

            wm.addView(iconView, layoutParams)
            activeRootView = iconView
            activeMode = MODE_RADIO
            isDismissing = false

            activeAnimator = ObjectAnimator.ofFloat(iconView, View.ROTATION, 0f, 360f).apply {
                duration = 3000L
                repeatCount = ObjectAnimator.INFINITE
                interpolator = LinearInterpolator()
                start()
            }
            true
        } catch (e: Exception) {
            NativeCrashRecorder.recordNonFatal(appContext, "NativeOverlay.attachRadio", e)
            removeActiveViewImmediate(appContext, clearModeKey = false)
            false
        }
    }

    private fun attachDraggableBehavior(
        appContext: Context,
        touchTarget: View,
        rootView: View,
        wm: WindowManager,
        params: WindowManager.LayoutParams,
        invertHorizontalFromRight: Boolean,
        onTap: () -> Unit
    ) {
        val touchSlop = ViewConfiguration.get(appContext).scaledTouchSlop
        var initialX = 0
        var initialY = 0
        var startRawX = 0f
        var startRawY = 0f
        var moved = false

        touchTarget.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    startRawX = event.rawX
                    startRawY = event.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - startRawX).toInt()
                    val dy = (event.rawY - startRawY).toInt()
                    if (abs(dx) > touchSlop || abs(dy) > touchSlop) {
                        moved = true
                    }
                    if (moved) {
                        params.x = initialX + if (invertHorizontalFromRight) -dx else dx
                        params.y = initialY + dy
                        try {
                            if (activeRootView === rootView) {
                                wm.updateViewLayout(rootView, params)
                            }
                        } catch (_: Exception) {}
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        onTap()
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun attachGardenBubbleOnMain(appContext: Context): Boolean {
        return try {
            removeActiveViewImmediate(appContext, clearModeKey = false)
            val wm = appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                ?: return false
            val prefs = appContext.getSharedPreferences(GARDEN_STATE_PREFS, Context.MODE_PRIVATE)

            appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY_ACTIVE_MODE, MODE_GARDEN)
                .putLong(KEY_ACTIVE_SEQ, System.currentTimeMillis())
                .apply()

            var isExpanded = false
            var cooldownFraction = 0f

            val root = FrameLayout(appContext).apply {
                clipChildren = false
                clipToPadding = false
            }

            val collapsedLayout = LinearLayout(appContext).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_HORIZONTAL
                clipChildren = false
                clipToPadding = false
                setPadding(dp(appContext, 6f), dp(appContext, 4f), dp(appContext, 6f), dp(appContext, 6f))
            }

            val orbSize = dp(appContext, 62f)
            val orbView = GardenProgressOrbView(appContext).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.parseColor("#06261C"))
                }
                elevation = dp(appContext, 8f).toFloat()
            }
            collapsedLayout.addView(orbView, LinearLayout.LayoutParams(orbSize, orbSize))

            val miniActionsRow = LinearLayout(appContext).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            val miniBtnSize = dp(appContext, 24f)
            val expandBg = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#E606241B"))
                setStroke(dp(appContext, 1.1f), Color.parseColor("#CCD4AF37"))
            }
            val expandMiniBtn = TextView(appContext).apply {
                text = "⇄"
                setTextColor(Color.parseColor("#FDE68A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                background = expandBg
                elevation = dp(appContext, 4f).toFloat()
            }
            val closeMiniBg = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#CC991B1B"))
                setStroke(dp(appContext, 1f), Color.parseColor("#66FFFFFF"))
            }
            val closeMiniBtn = TextView(appContext).apply {
                text = "✕"
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                background = closeMiniBg
                elevation = dp(appContext, 4f).toFloat()
            }
            miniActionsRow.addView(expandMiniBtn, LinearLayout.LayoutParams(miniBtnSize, miniBtnSize))
            miniActionsRow.addView(
                closeMiniBtn,
                LinearLayout.LayoutParams(miniBtnSize, miniBtnSize).apply {
                    leftMargin = dp(appContext, 6f)
                }
            )
            collapsedLayout.addView(
                miniActionsRow,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    topMargin = dp(appContext, 5f)
                }
            )

            val miniToastBg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(appContext, 10f).toFloat()
                setColor(Color.parseColor("#F207241B"))
                setStroke(dp(appContext, 1f), Color.parseColor("#D4AF37"))
            }
            val miniToast = TextView(appContext).apply {
                setTextColor(Color.parseColor("#FDE68A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                textDirection = View.TEXT_DIRECTION_RTL
                background = miniToastBg
                setPadding(dp(appContext, 8f), dp(appContext, 3f), dp(appContext, 8f), dp(appContext, 3f))
                visibility = View.GONE
                elevation = dp(appContext, 6f).toFloat()
            }
            collapsedLayout.addView(
                miniToast,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    topMargin = dp(appContext, 4f)
                }
            )

            val cardWidthPx = dp(appContext, 250f)
            val cardBg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(appContext, 18f).toFloat()
                setColor(Color.parseColor("#F508261D"))
                setStroke(dp(appContext, 1.4f), Color.parseColor("#CCD4AF37"))
            }
            val expandedCard = LinearLayout(appContext).apply {
                orientation = LinearLayout.VERTICAL
                background = cardBg
                elevation = dp(appContext, 10f).toFloat()
                layoutDirection = View.LAYOUT_DIRECTION_RTL
                setPadding(dp(appContext, 12f), dp(appContext, 10f), dp(appContext, 12f), dp(appContext, 12f))
                visibility = View.GONE
            }

            val headerRow = LinearLayout(appContext).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                layoutDirection = View.LAYOUT_DIRECTION_RTL
            }
            val cardTitle = TextView(appContext).apply {
                setTextColor(Color.parseColor("#FDE68A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                typeface = Typeface.DEFAULT_BOLD
                maxLines = 1
                ellipsize = TextUtils.TruncateAt.END
                textDirection = View.TEXT_DIRECTION_RTL
            }
            headerRow.addView(
                cardTitle,
                LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            )
            val headerBtnSize = dp(appContext, 26f)
            fun makeHeaderIconBtn(label: String, bgColor: String, strokeColor: String, fgColor: Int): TextView {
                val bg = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.parseColor(bgColor))
                    setStroke(dp(appContext, 1f), Color.parseColor(strokeColor))
                }
                return TextView(appContext).apply {
                    text = label
                    setTextColor(fgColor)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                    typeface = Typeface.DEFAULT_BOLD
                    gravity = Gravity.CENTER
                    background = bg
                }
            }
            val openGardenBtn = makeHeaderIconBtn("↗", "#26D4AF37", "#80D4AF37", Color.parseColor("#FDE68A"))
            val collapseBtn = makeHeaderIconBtn("▴", "#1AFFFFFF", "#40FFFFFF", Color.WHITE)
            val closeCardBtn = makeHeaderIconBtn("✕", "#CC991B1B", "#66FFFFFF", Color.WHITE)
            headerRow.addView(
                openGardenBtn,
                LinearLayout.LayoutParams(headerBtnSize, headerBtnSize).apply { marginStart = dp(appContext, 5f) }
            )
            headerRow.addView(
                collapseBtn,
                LinearLayout.LayoutParams(headerBtnSize, headerBtnSize).apply { marginStart = dp(appContext, 5f) }
            )
            headerRow.addView(
                closeCardBtn,
                LinearLayout.LayoutParams(headerBtnSize, headerBtnSize).apply { marginStart = dp(appContext, 5f) }
            )
            expandedCard.addView(
                headerRow,
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            )

            val phraseBg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(appContext, 12f).toFloat()
                setColor(Color.parseColor("#1AD4AF37"))
                setStroke(dp(appContext, 1f), Color.parseColor("#40D4AF37"))
            }
            val phraseView = TextView(appContext).apply {
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                typeface = Typeface.DEFAULT_BOLD
                setLineSpacing(0f, 1.32f)
                gravity = Gravity.CENTER
                textDirection = View.TEXT_DIRECTION_RTL
                maxLines = 4
                ellipsize = TextUtils.TruncateAt.END
                background = phraseBg
                setPadding(dp(appContext, 9f), dp(appContext, 8f), dp(appContext, 9f), dp(appContext, 8f))
            }
            expandedCard.addView(
                phraseView,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = dp(appContext, 8f) }
            )

            val progressLabel = TextView(appContext).apply {
                setTextColor(Color.parseColor("#D1FAE5"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                textDirection = View.TEXT_DIRECTION_RTL
            }
            expandedCard.addView(
                progressLabel,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = dp(appContext, 7f) }
            )

            val barTrack = FrameLayout(appContext).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = dp(appContext, 4f).toFloat()
                    setColor(Color.parseColor("#29FFFFFF"))
                }
            }
            val barFillBg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(appContext, 4f).toFloat()
                setColor(Color.parseColor("#D4AF37"))
            }
            val barFill = View(appContext).apply { background = barFillBg }
            val barTrackHeight = dp(appContext, 6f)
            val barMaxWidth = cardWidthPx - dp(appContext, 24f)
            barTrack.addView(barFill, FrameLayout.LayoutParams(0, barTrackHeight, Gravity.RIGHT))
            expandedCard.addView(
                barTrack,
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, barTrackHeight).apply {
                    topMargin = dp(appContext, 5f)
                }
            )

            val chipsRow = LinearLayout(appContext).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                layoutDirection = View.LAYOUT_DIRECTION_RTL
            }
            val chipViews = LinkedHashMap<String, TextView>()
            for (meta in gardenDhikrList) {
                val chip = TextView(appContext).apply {
                    text = meta.emoji
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                    gravity = Gravity.CENTER
                }
                chipViews[meta.key] = chip
                chipsRow.addView(
                    chip,
                    LinearLayout.LayoutParams(0, dp(appContext, 32f), 1f).apply {
                        marginStart = dp(appContext, 2f)
                        marginEnd = dp(appContext, 2f)
                    }
                )
            }
            expandedCard.addView(
                chipsRow,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = dp(appContext, 9f) }
            )

            val tapBtnBg = GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(Color.parseColor("#E5C158"), Color.parseColor("#B89020"))
            ).apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(appContext, 12f).toFloat()
            }
            val tapBtn = TextView(appContext).apply {
                text = "اغرس +١"
                setTextColor(Color.parseColor("#062018"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                textDirection = View.TEXT_DIRECTION_RTL
                background = tapBtnBg
                elevation = dp(appContext, 3f).toFloat()
            }
            expandedCard.addView(
                tapBtn,
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(appContext, 40f)).apply {
                    topMargin = dp(appContext, 9f)
                }
            )

            val cardFeedback = TextView(appContext).apply {
                setTextColor(Color.parseColor("#FDE68A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                textDirection = View.TEXT_DIRECTION_RTL
                visibility = View.GONE
            }
            expandedCard.addView(
                cardFeedback,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = dp(appContext, 6f) }
            )

            root.addView(
                collapsedLayout,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT
                )
            )
            root.addView(
                expandedCard,
                FrameLayout.LayoutParams(
                    cardWidthPx,
                    FrameLayout.LayoutParams.WRAP_CONTENT
                )
            )

            val displayMetrics = appContext.resources.displayMetrics
            val screenWidth = displayMetrics.widthPixels
            val screenHeight = displayMetrics.heightPixels
            val defaultY = getStatusBarOffsetPx(appContext) + dp(appContext, 120f)
            val maxY = (screenHeight - dp(appContext, 130f)).coerceAtLeast(getStatusBarOffsetPx(appContext))
            val savedY = prefs.getInt("saved_y", defaultY).coerceIn(getStatusBarOffsetPx(appContext), maxY)
            val savedX = prefs.getInt("saved_x", dp(appContext, 8f)).coerceAtLeast(dp(appContext, 4f))

            val layoutParams = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.RIGHT
                x = savedX
                y = savedY
            }

            fun getSelectedMeta(): GardenDhikrMeta {
                val key = prefs.getString("selected_type", "palm") ?: "palm"
                return gardenDhikrList.firstOrNull { it.key == key } ?: gardenDhikrList.first()
            }

            fun showFeedback(msg: String, isWarning: Boolean = false) {
                gardenFeedbackRunnable?.let { mainHandler.removeCallbacks(it) }
                val color = if (isWarning) Color.parseColor("#FCA5A5") else Color.parseColor("#FDE68A")
                miniToast.text = msg
                miniToast.setTextColor(color)
                cardFeedback.text = msg
                cardFeedback.setTextColor(color)
                if (isExpanded) {
                    cardFeedback.visibility = View.VISIBLE
                    miniToast.visibility = View.GONE
                } else {
                    miniToast.visibility = View.VISIBLE
                    cardFeedback.visibility = View.GONE
                }
                val r = Runnable {
                    miniToast.visibility = View.GONE
                    cardFeedback.visibility = View.GONE
                }
                gardenFeedbackRunnable = r
                mainHandler.postDelayed(r, 1700L)
            }

            fun isGardenBannedNow(): Boolean {
                val isPerm = prefs.getBoolean("ban_is_perm", false)
                if (isPerm) return true
                val until = prefs.getLong("ban_until_ms", 0L)
                return until > System.currentTimeMillis()
            }

            fun refreshUi() {
                val meta = getSelectedMeta()
                val curRaw = prefs.getInt("current_${meta.key}", 0)
                val pend = prefs.getInt("pending_${meta.key}", 0)
                val target = prefs.getInt("target_${meta.key}", meta.defaultTarget).coerceAtLeast(1)
                val banned = isGardenBannedNow()

                val orbBadgeText: String
                val ringRatio: Float
                val barLabel: String
                val completed: Boolean

                if (meta.key == "ikhlas") {
                    val totalIkhlas = prefs.getInt("ikhlas_remainder", 0) + pend
                    val rem = totalIkhlas % 10
                    val palacesNow = curRaw + (totalIkhlas / 10)
                    orbBadgeText = "$rem/10"
                    ringRatio = (rem / 10f).coerceIn(0f, 1f)
                    completed = palacesNow >= target
                    barLabel = "تقدّم القصر: $rem / 10 • القصور: $palacesNow / $target"
                } else {
                    val displayCur = curRaw + pend
                    completed = displayCur >= target
                    orbBadgeText = if (displayCur >= 100 && completed) "$displayCur✓" else "$displayCur/$target"
                    ringRatio = (displayCur.toFloat() / target.toFloat()).coerceIn(0f, 1f)
                    barLabel = if (completed) {
                        "اكتمل هذا الذكر: $displayCur / $target ✓"
                    } else {
                        "التقدّم: $displayCur / $target"
                    }
                }

                orbView.updateState(
                    emoji = meta.emoji,
                    badge = orbBadgeText,
                    progress = ringRatio,
                    cooldown = cooldownFraction,
                    completed = completed,
                    banned = banned
                )

                cardTitle.text = "${meta.shortTitle} ${meta.emoji}"
                phraseView.text = meta.phrase
                progressLabel.text = barLabel

                barFillBg.setColor(
                    if (completed) Color.parseColor("#10B981") else Color.parseColor("#D4AF37")
                )
                val fillW = (barMaxWidth * ringRatio).toInt().coerceIn(0, barMaxWidth)
                val barLp = barFill.layoutParams
                barLp.width = fillW
                barFill.layoutParams = barLp

                for (entry in chipViews) {
                    val selected = entry.key == meta.key
                    entry.value.background = GradientDrawable().apply {
                        shape = GradientDrawable.RECTANGLE
                        cornerRadius = dp(appContext, 10f).toFloat()
                        setColor(Color.parseColor(if (selected) "#38D4AF37" else "#12FFFFFF"))
                        setStroke(
                            dp(appContext, if (selected) 1.3f else 0.8f),
                            Color.parseColor(if (selected) "#FDE68A" else "#26FFFFFF")
                        )
                    }
                }

                tapBtn.alpha = if (banned) 0.5f else if (cooldownFraction > 0.01f) 0.72f else 1f
                tapBtn.text = if (banned) "موقوف مؤقتاً" else "اغرس +١"
            }

            fun clampAndApplyLayout(snapEdge: Boolean = false) {
                val activeWidth = if (isExpanded) cardWidthPx else dp(appContext, 74f)
                val minX = dp(appContext, 6f)
                val maxX = (screenWidth - activeWidth - dp(appContext, 6f)).coerceAtLeast(minX)
                val minY = getStatusBarOffsetPx(appContext)
                val maxAllowedY = (screenHeight - dp(appContext, if (isExpanded) 280f else 130f)).coerceAtLeast(minY)
                layoutParams.y = layoutParams.y.coerceIn(minY, maxAllowedY)
                val targetX = if (snapEdge) {
                    val centerFromRight = layoutParams.x + (activeWidth / 2)
                    if (centerFromRight > screenWidth / 2) maxX else minX
                } else {
                    layoutParams.x.coerceIn(minX, maxX)
                }
                if (snapEdge && abs(targetX - layoutParams.x) > dp(appContext, 4f)) {
                    gardenSnapAnimator?.cancel()
                    gardenSnapAnimator = ValueAnimator.ofInt(layoutParams.x, targetX).apply {
                        duration = 170L
                        interpolator = DecelerateInterpolator(1.8f)
                        addUpdateListener { anim ->
                            if (activeRootView === root) {
                                layoutParams.x = anim.animatedValue as Int
                                try {
                                    wm.updateViewLayout(root, layoutParams)
                                } catch (_: Exception) {}
                            }
                        }
                        start()
                    }
                } else {
                    layoutParams.x = targetX
                    try {
                        if (activeRootView === root) {
                            wm.updateViewLayout(root, layoutParams)
                        }
                    } catch (_: Exception) {}
                }
                prefs.edit()
                    .putInt("saved_x", targetX)
                    .putInt("saved_y", layoutParams.y)
                    .apply()
            }

            fun setExpanded(expand: Boolean) {
                isExpanded = expand
                collapsedLayout.visibility = if (expand) View.GONE else View.VISIBLE
                expandedCard.visibility = if (expand) View.VISIBLE else View.GONE
                miniToast.visibility = View.GONE
                cardFeedback.visibility = View.GONE
                refreshUi()
                clampAndApplyLayout(snapEdge = false)
            }

            fun handleGardenTap(sourceView: View) {
                val now = System.currentTimeMillis()
                if (isGardenBannedNow()) {
                    sourceView.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                    val msg = if (prefs.getBoolean("ban_is_perm", false)) {
                        "الحساب موقوف عن البستان"
                    } else {
                        "موقوف مؤقتاً بسبب الضغط السريع"
                    }
                    showFeedback(msg, isWarning = true)
                    refreshUi()
                    return
                }

                val meta = getSelectedMeta()
                val requiredMs = prefs.getInt("cooldown_${meta.key}", meta.defaultCooldownMs).coerceAtLeast(400)
                if (lastGardenTapMs > 0L) {
                    val elapsed = now - lastGardenTapMs
                    if (elapsed < requiredMs) {
                        gardenRapidViolationsMs.add(now)
                        val cutoff = now - 10_000L
                        gardenRapidViolationsMs.removeAll { it < cutoff }
                        val maxRapid = prefs.getInt("spam_max_rapid_taps", 6).coerceAtLeast(2)
                        if (gardenRapidViolationsMs.size >= maxRapid) {
                            gardenRapidViolationsMs.clear()
                            val nextStage = (prefs.getInt("ban_stage", 0) + 1).coerceIn(1, 4)
                            val isPerm = nextStage >= 4
                            val banMinutes = when {
                                isPerm -> 0
                                nextStage == 3 -> 1440
                                nextStage == 2 -> 60
                                else -> prefs.getInt("spam_ban_minutes", 5).coerceAtLeast(1)
                            }
                            prefs.edit()
                                .putInt("ban_stage", nextStage)
                                .putBoolean("ban_is_perm", isPerm)
                                .putInt("ban_duration_mins", banMinutes)
                                .putLong("ban_until_ms", if (isPerm) 0L else now + (banMinutes * 60_000L))
                                .putBoolean("pending_ban_triggered", true)
                                .putString("pending_ban_reason", "الضغط السريع المتكرر عبر الفقاعة العائمة")
                                .apply()
                            onGardenOverlayTapRecorded?.invoke()
                            sourceView.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                            showFeedback("تم إيقاف الغرس مؤقتاً بسبب الضغط السريع", isWarning = true)
                            refreshUi()
                            return
                        }
                        sourceView.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                        val remainToBan = maxRapid - gardenRapidViolationsMs.size
                        showFeedback(
                            if (remainToBan <= 2) "تنبيه: تمهّل حتى لا يتوقف البستان" else "تمهّل وسبّح بقلبك 🤍",
                            isWarning = remainToBan <= 2
                        )
                        return
                    }
                    gardenRapidViolationsMs.clear()
                }

                lastGardenTapMs = now
                val pendingKey = "pending_${meta.key}"
                val nextPending = prefs.getInt(pendingKey, 0) + 1
                prefs.edit().putInt(pendingKey, nextPending).apply()
                onGardenOverlayTapRecorded?.invoke()

                sourceView.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                sourceView.animate().cancel()
                sourceView.scaleX = 0.9f
                sourceView.scaleY = 0.9f
                sourceView.animate()
                    .scaleX(1f)
                    .scaleY(1f)
                    .setDuration(190L)
                    .setInterpolator(OvershootInterpolator(2.2f))
                    .start()

                if (meta.key == "ikhlas") {
                    val total = prefs.getInt("ikhlas_remainder", 0) + nextPending
                    if (total % 10 == 0) {
                        showFeedback("🏰 ما شاء الله! قصر جديد", isWarning = false)
                    }
                }

                gardenCooldownAnimator?.cancel()
                cooldownFraction = 1f
                refreshUi()
                gardenCooldownAnimator = ValueAnimator.ofFloat(1f, 0f).apply {
                    duration = requiredMs.toLong()
                    interpolator = LinearInterpolator()
                    addUpdateListener { anim ->
                        cooldownFraction = anim.animatedValue as Float
                        if (activeRootView === root) {
                            refreshUi()
                        }
                    }
                    start()
                }
            }

            fun attachGardenDrag(target: View, onTap: () -> Unit) {
                val touchSlop = ViewConfiguration.get(appContext).scaledTouchSlop
                var initialX = 0
                var initialY = 0
                var startRawX = 0f
                var startRawY = 0f
                var moved = false

                target.setOnTouchListener { _, event ->
                    when (event.actionMasked) {
                        MotionEvent.ACTION_DOWN -> {
                            gardenSnapAnimator?.cancel()
                            initialX = layoutParams.x
                            initialY = layoutParams.y
                            startRawX = event.rawX
                            startRawY = event.rawY
                            moved = false
                            true
                        }
                        MotionEvent.ACTION_MOVE -> {
                            val dx = (event.rawX - startRawX).toInt()
                            val dy = (event.rawY - startRawY).toInt()
                            if (abs(dx) > touchSlop || abs(dy) > touchSlop) {
                                moved = true
                            }
                            if (moved) {
                                layoutParams.x = initialX - dx
                                layoutParams.y = initialY + dy
                                clampAndApplyLayout(snapEdge = false)
                            }
                            true
                        }
                        MotionEvent.ACTION_UP -> {
                            if (moved) {
                                clampAndApplyLayout(snapEdge = true)
                            } else {
                                onTap()
                            }
                            true
                        }
                        else -> false
                    }
                }
            }

            expandMiniBtn.setOnClickListener { setExpanded(true) }
            collapseBtn.setOnClickListener { setExpanded(false) }
            closeMiniBtn.setOnClickListener { removeActiveViewImmediate(appContext, clearModeKey = true) }
            closeCardBtn.setOnClickListener { removeActiveViewImmediate(appContext, clearModeKey = true) }
            openGardenBtn.setOnClickListener {
                setExpanded(false)
                launchAppTarget(appContext, "dhikr_garden", 9074)
            }
            tapBtn.setOnClickListener { handleGardenTap(tapBtn) }

            for (entry in chipViews) {
                entry.value.setOnClickListener {
                    prefs.edit().putString("selected_type", entry.key).apply()
                    entry.value.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    refreshUi()
                    onGardenOverlayTapRecorded?.invoke()
                }
            }

            attachGardenDrag(orbView) { handleGardenTap(orbView) }
            attachGardenDrag(headerRow) {}

            refreshGardenViewsOnMain = { refreshUi() }
            refreshUi()

            wm.addView(root, layoutParams)
            activeRootView = root
            activeMode = MODE_GARDEN
            isDismissing = false
            onGardenOverlayVisibilityChanged?.invoke(true)
            clampAndApplyLayout(snapEdge = false)
            true
        } catch (e: Exception) {
            NativeCrashRecorder.recordNonFatal(appContext, "NativeOverlay.attachGarden", e)
            removeActiveViewImmediate(appContext, clearModeKey = false)
            false
        }
    }

    private fun removeActiveViewImmediate(appContext: Context, clearModeKey: Boolean) {
        autoDismissRunnable?.let { mainHandler.removeCallbacks(it) }
        autoDismissRunnable = null
        gardenFeedbackRunnable?.let { mainHandler.removeCallbacks(it) }
        gardenFeedbackRunnable = null
        gardenCooldownAnimator?.cancel()
        gardenCooldownAnimator = null
        gardenSnapAnimator?.cancel()
        gardenSnapAnimator = null
        refreshGardenViewsOnMain = null
        activeAnimator?.cancel()
        activeAnimator = null
        isDismissing = false

        val existing = activeRootView
        val wasGardenMode = activeMode == MODE_GARDEN
        activeRootView = null
        activeMode = null
        if (existing != null) {
            try {
                val wm = appContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                wm?.removeViewImmediate(existing)
            } catch (_: Exception) {}
        }
        if (clearModeKey) {
            try {
                appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).edit()
                    .remove(KEY_ACTIVE_MODE)
                    .remove(KEY_ACTIVE_DHIKR_TEXT)
                    .apply()
            } catch (_: Exception) {}
        }
        if (wasGardenMode) {
            onGardenOverlayVisibilityChanged?.invoke(false)
        }
    }

    private fun launchAppTarget(appContext: Context, target: String, reqCode: Int) {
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
            val pi = PendingIntent.getActivity(
                appContext,
                reqCode,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val opts = ActivityOptions.makeBasic().apply {
                    setPendingIntentBackgroundActivityStartMode(
                        ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
                    )
                }
                pi.send(appContext, 0, null, null, null, null, opts.toBundle())
            } else {
                pi.send()
            }
            launched = true
        } catch (_: Exception) {}
        if (!launched) {
            try {
                appContext.startActivity(launchIntent)
            } catch (_: Exception) {}
        }
    }

    private fun drawNextDhikrPhrase(appContext: Context): String {
        val flutterPrefs = appContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        val homePrefs = appContext.getSharedPreferences(HOME_WIDGET_PREFS, Context.MODE_PRIVATE)

        val pool = LinkedHashSet<String>(defaultDhikrPhrases)
        val customRaw = flutterPrefs.getString(KEY_CUSTOM_DHIKRS, null)
        if (!customRaw.isNullOrBlank()) {
            try {
                val arr = JSONArray(customRaw)
                for (i in 0 until arr.length()) {
                    val item = arr.optString(i).trim()
                    if (item.isNotEmpty()) {
                        pool.add(item)
                    }
                }
            } catch (_: Exception) {}
        }

        val poolList = pool.toList()
        if (poolList.isEmpty()) return defaultDhikrPhrases.first()

        val queue = ArrayList<String>()
        val rawQueue = homePrefs.getString(KEY_NATIVE_QUEUE, null)
        if (!rawQueue.isNullOrBlank()) {
            try {
                val arr = JSONArray(rawQueue)
                for (i in 0 until arr.length()) {
                    val item = arr.optString(i)
                    if (pool.contains(item)) {
                        queue.add(item)
                    }
                }
            } catch (_: Exception) {}
        }

        val lastPicked = homePrefs.getString(KEY_NATIVE_LAST_PICKED, null)
        if (queue.isEmpty()) {
            val bag = poolList.shuffled(Random.Default).toMutableList()
            if (bag.size > 1 && lastPicked != null && bag.first() == lastPicked) {
                val swapIdx = 1 + Random.Default.nextInt(bag.size - 1)
                val tmp = bag[0]
                bag[0] = bag[swapIdx]
                bag[swapIdx] = tmp
            }
            queue.addAll(bag)
        }

        val picked = queue.removeAt(0)
        val remainingJson = JSONArray()
        for (item in queue) {
            remainingJson.put(item)
        }
        homePrefs.edit()
            .putString(KEY_NATIVE_QUEUE, remainingJson.toString())
            .putString(KEY_NATIVE_LAST_PICKED, picked)
            .apply()
        return picked
    }

    private fun overlayWindowType(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
    }

    private fun getStatusBarOffsetPx(context: Context): Int {
        val resId = context.resources.getIdentifier("status_bar_height", "dimen", "android")
        val statusBar = if (resId > 0) context.resources.getDimensionPixelSize(resId) else dp(context, 24f)
        return statusBar + dp(context, 8f)
    }

    private fun dp(context: Context, value: Float): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value,
            context.resources.displayMetrics
        ).toInt()
    }

    private class GardenProgressOrbView(context: Context) : View(context) {
        private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#40FFFFFF")
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        private val progressPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#FDE68A")
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        private val cooldownPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#59D4AF37")
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        private val emojiPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            textAlign = Paint.Align.CENTER
            color = Color.WHITE
        }
        private val badgePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            textAlign = Paint.Align.CENTER
            color = Color.parseColor("#FDE68A")
            typeface = Typeface.DEFAULT_BOLD
        }
        private val arcRect = RectF()
        private var emoji: String = "🌴"
        private var badge: String = "0/60"
        private var progress: Float = 0f
        private var cooldown: Float = 0f
        private var completed: Boolean = false
        private var banned: Boolean = false

        fun updateState(
            emoji: String,
            badge: String,
            progress: Float,
            cooldown: Float,
            completed: Boolean,
            banned: Boolean
        ) {
            this.emoji = emoji
            this.badge = badge
            this.progress = progress.coerceIn(0f, 1f)
            this.cooldown = cooldown.coerceIn(0f, 1f)
            this.completed = completed
            this.banned = banned
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return
            val cx = w / 2f
            val cy = h / 2f
            val stroke = w * 0.068f
            val radius = (minOf(w, h) / 2f) - stroke

            bgPaint.color = if (banned) Color.parseColor("#450A0A") else Color.parseColor("#06261C")
            bgPaint.style = Paint.Style.FILL
            canvas.drawCircle(cx, cy, radius + (stroke * 0.45f), bgPaint)

            trackPaint.strokeWidth = stroke
            progressPaint.strokeWidth = stroke
            progressPaint.color = when {
                banned -> Color.parseColor("#EF4444")
                completed -> Color.parseColor("#10B981")
                else -> Color.parseColor("#FDE68A")
            }

            arcRect.set(cx - radius, cy - radius, cx + radius, cy + radius)
            canvas.drawCircle(cx, cy, radius, trackPaint)
            if (progress > 0f) {
                canvas.drawArc(arcRect, -90f, 360f * progress, false, progressPaint)
            }
            if (cooldown > 0.01f && !banned) {
                cooldownPaint.strokeWidth = stroke * 0.72f
                val inner = radius - (stroke * 0.95f)
                arcRect.set(cx - inner, cy - inner, cx + inner, cy + inner)
                canvas.drawArc(arcRect, -90f, 360f * cooldown, false, cooldownPaint)
            }

            emojiPaint.textSize = w * 0.34f
            canvas.drawText(emoji, cx, cy - (w * 0.01f), emojiPaint)

            badgePaint.textSize = w * 0.16f
            badgePaint.color = if (banned) Color.parseColor("#FCA5A5") else Color.parseColor("#FDE68A")
            canvas.drawText(badge, cx, cy + (w * 0.25f), badgePaint)
        }
    }

    private class RadioIconView(context: Context) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.FILL
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return
            val stroke = w * 0.055f
            paint.strokeWidth = stroke
            val bodyLeft = w * 0.25f
            val bodyTop = h * 0.40f
            val bodyRight = w * 0.75f
            val bodyBottom = h * 0.74f
            canvas.drawRoundRect(
                RectF(bodyLeft, bodyTop, bodyRight, bodyBottom),
                w * 0.07f,
                w * 0.07f,
                paint
            )
            canvas.drawLine(w * 0.36f, bodyTop, w * 0.66f, h * 0.23f, paint)
            canvas.drawCircle(w * 0.39f, h * 0.57f, w * 0.055f, fillPaint)
            canvas.drawLine(w * 0.54f, h * 0.52f, w * 0.66f, h * 0.52f, paint)
            canvas.drawLine(w * 0.54f, h * 0.62f, w * 0.66f, h * 0.62f, paint)
        }
    }
}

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
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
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

    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val HOME_WIDGET_PREFS = "HomeWidgetPreferences"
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
    private var activeRootView: View? = null
    private var activeMode: String? = null
    private var activeAnimator: Animator? = null
    private var autoDismissRunnable: Runnable? = null
    private var isDismissing: Boolean = false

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
            (activeMode == MODE_MORNING || activeMode == MODE_EVENING || activeMode == MODE_SURAH_MULK)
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

    private fun removeActiveViewImmediate(appContext: Context, clearModeKey: Boolean) {
        autoDismissRunnable?.let { mainHandler.removeCallbacks(it) }
        autoDismissRunnable = null
        activeAnimator?.cancel()
        activeAnimator = null
        isDismissing = false

        val existing = activeRootView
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

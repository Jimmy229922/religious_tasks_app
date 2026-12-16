package com.jimmy.religiousapp

import android.content.Context
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import java.util.Calendar
import kotlin.math.max
import kotlin.random.Random

class NativeSplashOverlay(context: Context) : FrameLayout(context) {
    companion object {
        private const val MIN_DISPLAY_MS = 1250L
        private const val FADE_OUT_MS = 240L
        private const val MAX_SAFETY_MS = 6000L
        private const val GOLD = 0xFFD4AF37.toInt()
        private const val GOLD_LIGHT = 0xFFFDE68A.toInt()
    }

    val isDarkTheme: Boolean = resolveIsDarkTheme(context)
    private val shownAtMs: Long = SystemClock.elapsedRealtime()
    private val handler = Handler(Looper.getMainLooper())
    private var dismissScheduled = false
    private var dismissed = false

    private val safetyRunnable = Runnable {
        dismissNow()
    }

    init {
        layoutDirection = View.LAYOUT_DIRECTION_RTL
        isClickable = true
        isFocusable = true

        addView(
            LatticeBackdropView(context, isDarkTheme),
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        )

        val contentWrapper = buildContentLayout(context)
        val scrollView = ScrollView(context).apply {
            isFillViewport = true
            isVerticalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER
            addView(
                contentWrapper,
                LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
            )
        }
        addView(
            scrollView,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        )

        ViewCompat.setOnApplyWindowInsetsListener(this) { _, insets ->
            val sysBars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            contentWrapper.setPadding(
                dp(20),
                sysBars.top + dp(24),
                dp(20),
                sysBars.bottom + dp(24)
            )
            insets
        }
        ViewCompat.requestApplyInsets(this)

        handler.postDelayed(safetyRunnable, MAX_SAFETY_MS)
    }

    fun requestDismiss() {
        if (dismissScheduled || dismissed) return
        dismissScheduled = true
        val elapsed = SystemClock.elapsedRealtime() - shownAtMs
        val remaining = max(0L, MIN_DISPLAY_MS - elapsed)
        handler.postDelayed({ dismissNow() }, remaining)
    }

    fun cancelAndDetach() {
        dismissed = true
        handler.removeCallbacksAndMessages(null)
        animate().cancel()
        (parent as? ViewGroup)?.removeView(this)
    }

    private fun dismissNow() {
        if (dismissed) return
        dismissed = true
        handler.removeCallbacksAndMessages(null)
        animate()
            .alpha(0f)
            .setDuration(FADE_OUT_MS)
            .withEndAction {
                (parent as? ViewGroup)?.removeView(this)
            }
            .start()
    }

    private fun buildContentLayout(context: Context): LinearLayout {
        val cairoBold = loadAssetTypeface("flutter_assets/assets/fonts/Cairo-Variable.ttf", Typeface.DEFAULT_BOLD)
        val amiriBold = loadAssetTypeface("flutter_assets/assets/fonts/Amiri-Bold.ttf", Typeface.SERIF)

        val titleColor = if (isDarkTheme) GOLD_LIGHT else 0xFF0F3D3E.toInt()
        val subtitleColor = if (isDarkTheme) 0xE0FFFFFF.toInt() else 0xFF78350F.toInt()
        val mutedColor = if (isDarkTheme) 0xB3FFFFFF.toInt() else 0xFF475569.toInt()
        val accentColor = if (isDarkTheme) GOLD_LIGHT else 0xFF0F766E.toInt()

        val root = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(20), dp(24), dp(20), dp(24))
        }

        root.addView(View(context), LinearLayout.LayoutParams(0, dp(10), 1f))

        val centerBlock = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        centerBlock.addView(buildLogoView(context))

        val titleView = TextView(context).apply {
            text = context.getString(R.string.splash_app_name)
            setTextColor(titleColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 34f)
            typeface = amiriBold
            gravity = Gravity.CENTER
            if (isDarkTheme) {
                setShadowLayer(8f, 0f, 3f, 0x73000000)
            }
        }
        centerBlock.addView(
            titleView,
            LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(18)
            }
        )

        val subtitleView = TextView(context).apply {
            text = "رفيقك اليومي في الطاعات والأذكار"
            setTextColor(subtitleColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = cairoBold
            gravity = Gravity.CENTER
        }
        centerBlock.addView(
            subtitleView,
            LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(6)
            }
        )

        val progressBar = ProgressBar(context).apply {
            isIndeterminate = true
            indeterminateTintList = ColorStateList.valueOf(accentColor)
        }
        centerBlock.addView(
            progressBar,
            LinearLayout.LayoutParams(dp(28), dp(28)).apply {
                topMargin = dp(28)
            }
        )

        val loadingView = TextView(context).apply {
            text = context.getString(R.string.splash_loading_message)
            setTextColor(mutedColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = cairoBold
            gravity = Gravity.CENTER
        }
        centerBlock.addView(
            loadingView,
            LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(12)
            }
        )

        val quoteCard = buildQuoteCard(context, amiriBold, titleColor)
        centerBlock.addView(
            quoteCard,
            LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(24)
            }
        )

        root.addView(
            centerBlock,
            LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
        )

        root.addView(View(context), LinearLayout.LayoutParams(0, dp(16), 1f))

        val footerBlock = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val versionText = resolveVersionName(context)
        val versionView = TextView(context).apply {
            text = if (versionText.isNotEmpty()) "v$versionText" else ""
            setTextColor(mutedColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            gravity = Gravity.CENTER
        }
        footerBlock.addView(
            versionView,
            LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
        )

        val copyrightView = TextView(context).apply {
            text = context.getString(R.string.splash_footer)
            setTextColor(withAlpha(mutedColor, 0.8f))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = cairoBold
            gravity = Gravity.CENTER
        }
        footerBlock.addView(
            copyrightView,
            LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(4)
            }
        )

        root.addView(
            footerBlock,
            LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
        )

        return root
    }

    private fun buildLogoView(context: Context): FrameLayout {
        val outerSize = dp(152)
        val borderPx = dp(3)
        val circleBg = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(if (isDarkTheme) 0xFF0A241D.toInt() else Color.WHITE)
            setStroke(borderPx, GOLD)
        }

        val container = FrameLayout(context).apply {
            background = circleBg
            elevation = dp(12).toFloat()
            setPadding(borderPx, borderPx, borderPx, borderPx)
        }

        val imageView = ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            clipToOutline = true
            outlineProvider = object : ViewOutlineProvider() {
                override fun getOutline(view: View, outline: Outline) {
                    outline.setOval(0, 0, view.width, view.height)
                }
            }
            val assetPath = if (isDarkTheme) {
                "flutter_assets/assets/icon/app_icon_dark.webp"
            } else {
                "flutter_assets/assets/icon/app_icon_light.webp"
            }
            val bitmap = decodeSampledAssetBitmap(assetPath, dp(152))
            if (bitmap != null) {
                setImageBitmap(bitmap)
            } else {
                setImageResource(R.mipmap.ic_launcher)
            }
        }

        container.addView(
            imageView,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        )
        container.layoutParams = LinearLayout.LayoutParams(outerSize, outerSize)
        return container
    }

    private fun buildQuoteCard(
        context: Context,
        amiriBold: Typeface,
        textColor: Int
    ): FrameLayout {
        val quotes = context.resources.getStringArray(R.array.splash_quotes)
        val quote = if (quotes.isNotEmpty()) {
            quotes[Random.nextInt(quotes.size)]
        } else {
            "أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ"
        }

        val cardBg = GradientDrawable(
            GradientDrawable.Orientation.TOP_BOTTOM,
            if (isDarkTheme) {
                intArrayOf(0xFF0E211E.toInt(), 0xFF0A171C.toInt())
            } else {
                intArrayOf(0xFFFFFDF8.toInt(), 0xFFF8F0DB.toInt())
            }
        ).apply {
            cornerRadius = dp(20).toFloat()
            setStroke(dp(1), withAlpha(GOLD, if (isDarkTheme) 0.5f else 0.7f))
        }

        val card = FrameLayout(context).apply {
            background = cardBg
            elevation = dp(4).toFloat()
            setPadding(dp(20), dp(16), dp(20), dp(16))
        }

        val quoteText = TextView(context).apply {
            text = quote
            setTextColor(textColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 20f)
            typeface = amiriBold
            gravity = Gravity.CENTER
            setLineSpacing(0f, 1.35f)
        }
        card.addView(
            quoteText,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
        )
        return card
    }

    private fun loadAssetTypeface(assetPath: String, fallback: Typeface): Typeface {
        return try {
            Typeface.createFromAsset(context.assets, assetPath)
        } catch (_: Exception) {
            fallback
        }
    }

    private fun decodeSampledAssetBitmap(assetPath: String, targetPx: Int): Bitmap? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.assets.open(assetPath).use { stream ->
                BitmapFactory.decodeStream(stream, null, bounds)
            }
            var sampleSize = 1
            while ((bounds.outWidth / sampleSize) > targetPx * 2 &&
                (bounds.outHeight / sampleSize) > targetPx * 2
            ) {
                sampleSize *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            context.assets.open(assetPath).use { stream ->
                BitmapFactory.decodeStream(stream, null, opts)
            }
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveVersionName(context: Context): String {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageInfo(
                    context.packageName,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                context.packageManager.getPackageInfo(context.packageName, 0)
            }
            info.versionName ?: ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun resolveIsDarkTheme(context: Context): Boolean {
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val mode = prefs.getString("flutter.app_theme_mode_v1", null)
                ?: prefs.getString("flutter.app_theme_mode", null)
            when (mode) {
                "dark" -> true
                "light" -> false
                "dynamic" -> {
                    val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
                    hour < 6 || hour >= 17
                }
                else -> {
                    val uiNight = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                    uiNight == Configuration.UI_MODE_NIGHT_YES
                }
            }
        } catch (_: Exception) {
            val uiNight = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            uiNight == Configuration.UI_MODE_NIGHT_YES
        }
    }

    private fun withAlpha(color: Int, alpha: Float): Int {
        val a = (alpha.coerceIn(0f, 1f) * 255).toInt()
        return (color and 0x00FFFFFF) or (a shl 24)
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    private class LatticeBackdropView(
        context: Context,
        private val isDark: Boolean
    ) : View(context) {
        private val bgPaint = Paint()
        private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = resources.displayMetrics.density
            color = if (isDark) 0x14D4AF37 else 0x24D4AF37
        }
        private val step = 32f * resources.displayMetrics.density
        private val half = 9f * resources.displayMetrics.density
        private val path = Path()

        override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
            super.onSizeChanged(w, h, oldw, oldh)
            val colors = if (isDark) {
                intArrayOf(0xFF041D16.toInt(), 0xFF07281F.toInt(), 0xFF041410.toInt())
            } else {
                intArrayOf(0xFFFFFDF7.toInt(), 0xFFF8F0DB.toInt(), 0xFFFFFBF0.toInt())
            }
            bgPaint.shader = LinearGradient(
                0f, 0f, 0f, h.toFloat(),
                colors, null, Shader.TileMode.CLAMP
            )
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bgPaint)
            var x = 0f
            while (x <= width + step) {
                var y = 0f
                while (y <= height + step) {
                    path.reset()
                    path.moveTo(x, y - half)
                    path.lineTo(x + half, y)
                    path.lineTo(x, y + half)
                    path.lineTo(x - half, y)
                    path.close()
                    canvas.drawPath(path, linePaint)
                    y += step
                }
                x += step
            }
        }
    }
}

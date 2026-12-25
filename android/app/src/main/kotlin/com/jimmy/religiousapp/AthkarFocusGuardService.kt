package com.jimmy.religiousapp

import android.app.AlarmManager
import android.app.AppOpsManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class AthkarFocusGuardService : Service() {

    private val handler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var currentOverlayIsMorning: Boolean? = null
    private var isForegroundStarted = false
    private var cachedExemptPackages: Set<String> = emptySet()

    private val pollRunnable = object : Runnable {
        override fun run() {
            val activeType = evaluatePendingAthkarType(applicationContext)
            if (activeType == null || !hasUsageAccess(applicationContext) || !NativeOverlayController.canDrawOverlays(applicationContext)) {
                removeOverlay()
                stopSelf()
                return
            }

            val topPkg = detectForegroundPackage(applicationContext)
            if (topPkg == null || isExemptPackage(applicationContext, topPkg)) {
                removeOverlay()
            } else {
                showOverlay(activeType == TYPE_MORNING)
            }
            handler.postDelayed(this, POLL_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        cachedExemptPackages = buildDynamicExemptPackages(applicationContext)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                removeOverlay()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_SNOOZE -> {
                snoozeFiveMinutes(applicationContext)
                removeOverlay()
                stopSelf()
                return START_NOT_STICKY
            }
        }

        val pendingType = evaluatePendingAthkarType(applicationContext)
        if (pendingType == null || !hasUsageAccess(applicationContext) || !NativeOverlayController.canDrawOverlays(applicationContext)) {
            removeOverlay()
            stopSelf()
            return START_NOT_STICKY
        }

        if (!isForegroundStarted) {
            ensureChannel(this)
            startForeground(NOTIFICATION_ID, buildNotification(pendingType == TYPE_MORNING))
            isForegroundStarted = true
        }

        handler.removeCallbacks(pollRunnable)
        handler.post(pollRunnable)
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(pollRunnable)
        removeOverlay()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun buildNotification(isMorning: Boolean): Notification {
        val label = if (isMorning) "أذكار الصباح" else "أذكار المساء"
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("widget_target", if (isMorning) "athkar_morning" else "athkar_evening")
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val openPi = PendingIntent.getActivity(this, 9401, openIntent, piFlags)

        val snoozeIntent = Intent(this, AthkarFocusGuardService::class.java).apply {
            action = ACTION_SNOOZE
        }
        val snoozePi = PendingIntent.getService(this, 9402, snoozeIntent, piFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("وضع الالتزام الاختياري نشط")
            .setContentText("أتمم $label لإنهاء وضع التركيز تلقائياً")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(openPi)
            .addAction(0, "تأجيل ٥ دقائق", snoozePi)
            .build()
    }

    private fun showOverlay(isMorning: Boolean) {
        if (overlayView != null && currentOverlayIsMorning == isMorning) return
        removeOverlay()

        val wm = windowManager ?: return
        val density = resources.displayMetrics.density
        fun dp(value: Int): Int = (value * density).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#E6061A14"))
            setPadding(dp(24), dp(32), dp(24), dp(32))
            isClickable = true
            isFocusable = true
        }

        val cardBg = GradientDrawable().apply {
            setColor(Color.parseColor("#0D261F"))
            cornerRadius = dp(26).toFloat()
            setStroke(dp(1), Color.parseColor("#D4AF37"))
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = cardBg
            setPadding(dp(22), dp(26), dp(22), dp(22))
        }

        val titleView = TextView(this).apply {
            text = if (isMorning) "حان وقت أذكار الصباح ☀️" else "حان وقت أذكار المساء 🌙"
            setTextColor(Color.parseColor("#FDE68A"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 21f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }

        val subtitleView = TextView(this).apply {
            text = if (isMorning) {
                "ابدأ يومك بحصن أذكار الصباح في رفيق المسلم.\nبمجرد إتمامها سيُفتح لك كل شيء تلقائياً."
            } else {
                "حصّن نفسك بأذكار المساء في رفيق المسلم.\nبمجرد إتمامها سيُفتح لك كل شيء تلقائياً."
            }
            setTextColor(Color.parseColor("#E2E8F0"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            gravity = Gravity.CENTER
            setLineSpacing(dp(4).toFloat(), 1.1f)
            setPadding(0, dp(12), 0, dp(8))
        }

        val noteView = TextView(this).apply {
            text = "هذه الميزة اختيارية تماماً وقد فعّلتها بنفسك من الإعدادات، ولا يتم جمع أي بيانات عن تطبيقاتك."
            setTextColor(Color.parseColor("#94A3B8"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            gravity = Gravity.CENTER
            setPadding(0, dp(4), 0, dp(20))
        }

        val primaryBg = GradientDrawable().apply {
            setColor(Color.parseColor("#D4AF37"))
            cornerRadius = dp(14).toFloat()
        }
        val readBtn = Button(this).apply {
            text = if (isMorning) "اقرأ أذكار الصباح الآن" else "اقرأ أذكار المساء الآن"
            setTextColor(Color.parseColor("#041D16"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.DEFAULT_BOLD
            background = primaryBg
            isAllCaps = false
            setOnClickListener {
                removeOverlay()
                val launch = Intent(this@AthkarFocusGuardService, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    putExtra("widget_target", if (isMorning) "athkar_morning" else "athkar_evening")
                }
                startActivity(launch)
            }
        }

        val secondaryBg = GradientDrawable().apply {
            setColor(Color.TRANSPARENT)
            cornerRadius = dp(14).toFloat()
            setStroke(dp(1), Color.parseColor("#66FDE68A"))
        }
        val snoozeBtn = Button(this).apply {
            text = "طوارئ — تأجيل ٥ دقائق"
            setTextColor(Color.parseColor("#FDE68A"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            typeface = Typeface.DEFAULT_BOLD
            background = secondaryBg
            isAllCaps = false
            setOnClickListener {
                snoozeFiveMinutes(applicationContext)
                removeOverlay()
                stopSelf()
            }
        }

        val disableLink = TextView(this).apply {
            text = "إيقاف وضع الالتزام من الإعدادات"
            setTextColor(Color.parseColor("#CBD5E1"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            gravity = Gravity.CENTER
            setPadding(dp(8), dp(14), dp(8), dp(4))
            setOnClickListener {
                removeOverlay()
                val openSettings = Intent(this@AthkarFocusGuardService, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    putExtra("widget_target", "focus_guard_settings")
                }
                startActivity(openSettings)
            }
        }

        card.addView(titleView)
        card.addView(subtitleView)
        card.addView(noteView)
        card.addView(
            readBtn,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(48)),
        )
        val snoozeLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            dp(44),
        ).apply {
            topMargin = dp(10)
        }
        card.addView(snoozeBtn, snoozeLp)
        card.addView(disableLink)

        val cardLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        )
        root.addView(card, cardLp)

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            type,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT,
        )
        try {
            wm.addView(root, params)
            overlayView = root
            currentOverlayIsMorning = isMorning
        } catch (_: Exception) {
            overlayView = null
            currentOverlayIsMorning = null
        }
    }

    private fun removeOverlay() {
        val view = overlayView ?: return
        try {
            windowManager?.removeView(view)
        } catch (_: Exception) {}
        overlayView = null
        currentOverlayIsMorning = null
    }

    private fun isExemptPackage(context: Context, pkg: String): Boolean {
        val lower = pkg.lowercase(Locale.ROOT)
        if (lower == context.packageName.lowercase(Locale.ROOT)) return true
        if (cachedExemptPackages.contains(lower)) return true
        if (EXACT_EXEMPT_PACKAGES.contains(lower)) return true
        return EXEMPT_KEYWORDS.any { lower.contains(it) }
    }

    private fun buildDynamicExemptPackages(context: Context): Set<String> {
        val set = mutableSetOf<String>()
        try {
            val homeIntent = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
            }
            val homePkg = context.packageManager.resolveActivity(homeIntent, 0)?.activityInfo?.packageName
            if (!homePkg.isNullOrBlank()) set.add(homePkg.lowercase(Locale.ROOT))
        } catch (_: Exception) {}
        try {
            val smsPkg = Telephony.Sms.getDefaultSmsPackage(context)
            if (!smsPkg.isNullOrBlank()) set.add(smsPkg.lowercase(Locale.ROOT))
        } catch (_: Exception) {}
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val tm = context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
                val dialerPkg = tm?.defaultDialerPackage
                if (!dialerPkg.isNullOrBlank()) set.add(dialerPkg.lowercase(Locale.ROOT))
            }
        } catch (_: Exception) {}
        return set
    }

    private fun detectForegroundPackage(context: Context): String? {
        try {
            val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val end = System.currentTimeMillis()
            val begin = end - 12_000L
            val events = usm.queryEvents(begin, end)
            val event = UsageEvents.Event()
            var latestPkg: String? = null
            var latestTs = 0L
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                if (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND ||
                    (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                        event.eventType == UsageEvents.Event.ACTIVITY_RESUMED)
                ) {
                    if (event.timeStamp >= latestTs && !event.packageName.isNullOrBlank()) {
                        latestTs = event.timeStamp
                        latestPkg = event.packageName
                    }
                }
            }
            return latestPkg
        } catch (_: Exception) {
            return null
        }
    }

    companion object {
        const val PREFS_NAME = "AthkarFocusGuardPrefs"
        const val KEY_ENABLED = "focus_guard_enabled"
        const val KEY_MORNING_DONE_DATE = "morning_done_date"
        const val KEY_EVENING_DONE_DATE = "evening_done_date"
        const val KEY_SNOOZE_UNTIL_MS = "snooze_until_ms"
        const val KEY_MORNING_START_MINUTES = "morning_start_minutes"
        const val KEY_EVENING_START_MINUTES = "evening_start_minutes"

        const val ACTION_STOP = "com.jimmy.religiousapp.FOCUS_GUARD_STOP"
        const val ACTION_SNOOZE = "com.jimmy.religiousapp.FOCUS_GUARD_SNOOZE"

        private const val CHANNEL_ID = "athkar_focus_guard_v1"
        private const val NOTIFICATION_ID = 9410
        private const val WAKE_REQUEST_CODE = 9411
        private const val POLL_INTERVAL_MS = 1200L
        private const val SNOOZE_DURATION_MS = 5 * 60 * 1000L

        private const val TYPE_MORNING = 1
        private const val TYPE_EVENING = 2

        private val EXACT_EXEMPT_PACKAGES = setOf(
            "com.android.settings",
            "com.android.systemui",
            "com.android.packageinstaller",
            "com.google.android.packageinstaller",
            "com.android.phone",
            "com.android.server.telecom",
            "com.google.android.dialer",
            "com.android.contacts",
            "com.google.android.apps.messaging",
            "com.android.mms",
            "com.samsung.android.incallui",
            "com.samsung.android.dialer",
            "com.android.emergency",
            "com.google.android.gms",
        )

        private val EXEMPT_KEYWORDS = listOf(
            "dialer",
            "incallui",
            "telecom",
            "emergency",
            "inputmethod",
            "keyboard",
            "gboard",
            "swiftkey",
            "permissioncontroller",
            "launcher",
            "nexuslauncher",
        )

        fun hasUsageAccess(context: Context): Boolean {
            return try {
                val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    appOps.unsafeCheckOpNoThrow(
                        AppOpsManager.OPSTR_GET_USAGE_STATS,
                        Process.myUid(),
                        context.packageName,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    appOps.checkOpNoThrow(
                        AppOpsManager.OPSTR_GET_USAGE_STATS,
                        Process.myUid(),
                        context.packageName,
                    )
                }
                mode == AppOpsManager.MODE_ALLOWED
            } catch (_: Exception) {
                false
            }
        }

        fun openUsageAccessSettings(context: Context) {
            try {
                val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                context.startActivity(intent)
            } catch (_: Exception) {
                try {
                    val fallback = Intent(Settings.ACTION_SETTINGS).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK
                    }
                    context.startActivity(fallback)
                } catch (_: Exception) {}
            }
        }

        fun saveConfig(
            context: Context,
            enabled: Boolean,
            morningStartMinutes: Int,
            eveningStartMinutes: Int,
            morningDoneToday: Boolean?,
            eveningDoneToday: Boolean?,
        ) {
            val today = todayKey()
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().apply {
                putBoolean(KEY_ENABLED, enabled)
                putInt(KEY_MORNING_START_MINUTES, morningStartMinutes.coerceIn(0, 1439))
                putInt(KEY_EVENING_START_MINUTES, eveningStartMinutes.coerceIn(0, 1439))
                if (morningDoneToday == true) putString(KEY_MORNING_DONE_DATE, today)
                if (eveningDoneToday == true) putString(KEY_EVENING_DONE_DATE, today)
            }.apply()
            syncState(context)
        }

        fun markCompleted(context: Context, isMorning: Boolean) {
            val today = todayKey()
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putString(if (isMorning) KEY_MORNING_DONE_DATE else KEY_EVENING_DONE_DATE, today)
                .apply()
            syncState(context)
        }

        fun snoozeFiveMinutes(context: Context) {
            val until = System.currentTimeMillis() + SNOOZE_DURATION_MS
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putLong(KEY_SNOOZE_UNTIL_MS, until).apply()
            scheduleWakeCheck(context, until)
        }

        private fun scheduleWakeCheck(context: Context, triggerAtMs: Long) {
            try {
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                val intent = Intent(context, AthkarFocusGuardWakeReceiver::class.java)
                val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
                val pi = PendingIntent.getBroadcast(context, WAKE_REQUEST_CODE, intent, piFlags)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                } else {
                    alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                }
            } catch (_: Exception) {}
        }

        private fun todayKey(): String {
            return SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        }

        fun evaluatePendingAthkarType(context: Context): Int? {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            if (!prefs.getBoolean(KEY_ENABLED, false)) return null
            val snoozeUntil = prefs.getLong(KEY_SNOOZE_UNTIL_MS, 0L)
            if (snoozeUntil > System.currentTimeMillis()) return null

            val now = Calendar.getInstance()
            val nowMinutes = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE)
            val morningStart = prefs.getInt(KEY_MORNING_START_MINUTES, 6 * 60)
            val eveningStart = prefs.getInt(KEY_EVENING_START_MINUTES, 16 * 60)
            val today = todayKey()

            val inMorning = nowMinutes in morningStart until 13 * 60
            val inEvening = nowMinutes >= eveningStart || nowMinutes < 2 * 60

            if (inMorning) {
                val done = prefs.getString(KEY_MORNING_DONE_DATE, null) == today
                return if (done) null else TYPE_MORNING
            }
            if (inEvening) {
                val done = prefs.getString(KEY_EVENING_DONE_DATE, null) == today
                return if (done) null else TYPE_EVENING
            }
            return null
        }

        fun syncState(context: Context) {
            val pending = evaluatePendingAthkarType(context)
            val ready = pending != null &&
                hasUsageAccess(context) &&
                NativeOverlayController.canDrawOverlays(context)
            val intent = Intent(context, AthkarFocusGuardService::class.java)
            if (ready) {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(intent)
                    } else {
                        context.startService(intent)
                    }
                } catch (_: Exception) {}
            } else {
                try {
                    context.stopService(intent)
                } catch (_: Exception) {}
            }
        }

        private fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "وضع الالتزام بالأذكار (اختياري)",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "يعمل فقط عند تفعيل المستخدم لوضع التركيز في وقت الأذكار"
                setSound(null, null)
                enableVibration(false)
            }
            nm.createNotificationChannel(channel)
        }
    }
}

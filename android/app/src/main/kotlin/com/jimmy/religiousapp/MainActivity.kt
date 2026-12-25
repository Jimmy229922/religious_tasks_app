package com.jimmy.religiousapp

import android.accounts.AccountManager
import android.app.Activity
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.lang.ref.WeakReference
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : AudioServiceActivity() {
    private var pendingAccountResult: MethodChannel.Result? = null
    private var qiblaSensorHandler: QiblaSensorHandler? = null
    private var methodChannel: MethodChannel? = null
    private var assetPackChannel: MethodChannel? = null
    private var pendingWidgetTarget: String? = null
    private var communityChimePlayer: MediaPlayer? = null
    private var salawatPreviewPlayer: MediaPlayer? = null
    private var gardenAmbientTrack: AudioTrack? = null
    private var gardenFadeRunnable: Runnable? = null
    private val assetExecutor = Executors.newFixedThreadPool(4)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var isActivityResumed: Boolean = false

    companion object {
        private const val REQUEST_CODE_PICK_ACCOUNT = 1009
        private const val AUDIO_SERVICE_ENGINE_ID = "audio_service_engine"
        @Volatile
        private var hasLiveUiEngine = false
        @Volatile
        private var activeUiActivityRef: WeakReference<MainActivity>? = null
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        applyCompatEdgeToEdge()
        super.onCreate(savedInstanceState)
        volumeControlStream = AudioManager.STREAM_MUSIC
        NativeCrashRecorder.install(applicationContext)
        activeUiActivityRef = WeakReference(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.decorView.isForceDarkAllowed = false
        }
        extractWidgetTarget(intent)
        deliverPendingWidgetTarget()
    }

    private fun applyCompatEdgeToEdge() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val lp = window.attributes
            lp.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = lp
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT < 35) {
            @Suppress("DEPRECATION")
            window.statusBarColor = Color.TRANSPARENT
            @Suppress("DEPRECATION")
            window.navigationBarColor = Color.TRANSPARENT
        }
    }

    override fun onResume() {
        super.onResume()
        isActivityResumed = true
        activeUiActivityRef = WeakReference(this)
    }

    override fun onPause() {
        isActivityResumed = false
        super.onPause()
    }

    private fun deliverPendingWidgetTarget() {
        val target = pendingWidgetTarget ?: return
        mainHandler.postDelayed({
            if (pendingWidgetTarget != target) return@postDelayed
            methodChannel?.invokeMethod("openWidgetTarget", target, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (pendingWidgetTarget == target) {
                        pendingWidgetTarget = null
                    }
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}

                override fun notImplemented() {}
            })
        }, 700)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val target = resolveWidgetTarget(intent)
        if (!target.isNullOrBlank()) {
            applyLockScreenForTarget(target)
            pendingWidgetTarget = target
            methodChannel?.invokeMethod("openWidgetTarget", target, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (pendingWidgetTarget == target) {
                        pendingWidgetTarget = null
                    }
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}

                override fun notImplemented() {}
            })
        }
    }

    private fun applyLockScreenForTarget(target: String?) {
        if (target == "athkar_auto_morning" || target == "athkar_auto_evening") {
            setLockScreenPresentation(true)
            try {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.cancel(7110)
                nm.cancel(7111)
            } catch (_: Exception) {}
        }
    }

    private fun setLockScreenPresentation(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(enabled)
            setTurnScreenOn(enabled)
        } else {
            @Suppress("DEPRECATION")
            if (enabled) {
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
                )
            } else {
                window.clearFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
                )
            }
        }
    }

    private fun resolveWidgetTarget(intent: Intent?): String? {
        val explicit = intent?.getStringExtra("widget_target")
        if (!explicit.isNullOrBlank()) return explicit
        val data = intent?.data ?: return null
        if (data.scheme == "rafiq" && data.host == "quran" && data.path == "/surah_mulk") {
            return "surah_mulk"
        }
        if (data.scheme == "rafiq" && data.host == "circle") {
            val rawCode = data.getQueryParameter("code")?.trim().orEmpty()
            return if (rawCode.isNotEmpty()) "circle:$rawCode" else "circle"
        }
        if (data.scheme == "rafiq" && data.host == "athkar") {
            return when (data.path) {
                "/morning" -> "athkar_morning"
                "/evening" -> "athkar_evening"
                "/auto_morning" -> "athkar_auto_morning"
                "/auto_evening" -> "athkar_auto_evening"
                else -> "athkar"
            }
        }
        return null
    }

    private fun extractWidgetTarget(intent: Intent?) {
        val target = resolveWidgetTarget(intent)
        if (!target.isNullOrBlank()) {
            applyLockScreenForTarget(target)
            pendingWidgetTarget = target
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            if (AdhanPlaybackService.shouldStopOnVolumeKey(this)) {
                try {
                    val intent = Intent(this, AdhanPlaybackService::class.java).apply {
                        action = AdhanPlaybackService.ACTION_VOLUME_STOP
                    }
                    startService(intent)
                } catch (_: Exception) {}
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_CODE_PICK_ACCOUNT) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val accountName = data.getStringExtra(AccountManager.KEY_ACCOUNT_NAME)
                pendingAccountResult?.success(accountName)
            } else {
                pendingAccountResult?.success(null)
            }
            pendingAccountResult = null
        }
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val liveActivity = activeUiActivityRef?.get()
        val otherLiveUi = liveActivity != null &&
            liveActivity !== this &&
            !liveActivity.isFinishing &&
            !liveActivity.isDestroyed
        val cached = FlutterEngineCache.getInstance().get(AUDIO_SERVICE_ENGINE_ID)
        if (cached != null) {
            val engineHealthy = cached.dartExecutor.isExecutingDart
            val keepCached = !otherLiveUi && engineHealthy && (hasLiveUiEngine || isBackgroundAudioRunning())
            if (!keepCached) {
                FlutterEngineCache.getInstance().remove(AUDIO_SERVICE_ENGINE_ID)
                if (!otherLiveUi) {
                    try {
                        cached.destroy()
                    } catch (_: Exception) {}
                    hasLiveUiEngine = false
                }
            }
        }
        return super.provideFlutterEngine(context)
    }

    private fun fetchInstallReferrer(result: MethodChannel.Result) {
        val replied = AtomicBoolean(false)
        fun reply(action: () -> Unit) {
            if (replied.compareAndSet(false, true)) {
                mainHandler.post(action)
            }
        }
        val client = try {
            InstallReferrerClient.newBuilder(applicationContext).build()
        } catch (e: Exception) {
            result.error("REFERRER_UNAVAILABLE", e.message, null)
            return
        }
        mainHandler.postDelayed({
            reply { result.error("REFERRER_UNAVAILABLE", "timeout", null) }
            try {
                client.endConnection()
            } catch (_: Exception) {
            }
        }, 10000L)
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    when (responseCode) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> {
                            val referrer = try {
                                client.installReferrer?.installReferrer ?: ""
                            } catch (e: Exception) {
                                null
                            }
                            reply {
                                if (referrer != null) {
                                    result.success(referrer)
                                } else {
                                    result.error("REFERRER_UNAVAILABLE", "read_failed", null)
                                }
                            }
                        }
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED -> {
                            reply { result.success("") }
                        }
                        else -> {
                            reply {
                                result.error("REFERRER_UNAVAILABLE", "code_$responseCode", null)
                            }
                        }
                    }
                    try {
                        client.endConnection()
                    } catch (_: Exception) {
                    }
                }

                override fun onInstallReferrerServiceDisconnected() {
                    reply { result.error("REFERRER_UNAVAILABLE", "disconnected", null) }
                }
            })
        } catch (e: Exception) {
            reply { result.error("REFERRER_UNAVAILABLE", e.message, null) }
        }
    }

    private fun stopSalawatPreviewPlayer() {
        salawatPreviewPlayer?.let { player ->
            try {
                if (player.isPlaying) player.stop()
                player.release()
            } catch (_: Exception) {}
        }
        salawatPreviewPlayer = null
    }

    private fun startSalawatPreview(voiceId: String, filePath: String?) {
        stopSalawatPreviewPlayer()
        try {
            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                setOnCompletionListener { finished ->
                    try {
                        finished.release()
                    } catch (_: Exception) {}
                    if (salawatPreviewPlayer === finished) {
                        salawatPreviewPlayer = null
                    }
                }
                setOnErrorListener { failed, _, _ ->
                    try {
                        failed.release()
                    } catch (_: Exception) {}
                    if (salawatPreviewPlayer === failed) {
                        salawatPreviewPlayer = null
                    }
                    true
                }
            }
            when {
                voiceId == "system" -> {
                    val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    if (uri == null) {
                        player.release()
                        return
                    }
                    player.setDataSource(applicationContext, uri)
                }
                !filePath.isNullOrBlank() && File(filePath).let { it.exists() && it.length() >= 4096L } -> {
                    player.setDataSource(filePath)
                }
                else -> {
                    val descriptor = resources.openRawResourceFd(R.raw.salawat_sound)
                    if (descriptor == null) {
                        player.release()
                        return
                    }
                    player.setDataSource(descriptor.fileDescriptor, descriptor.startOffset, descriptor.length)
                    descriptor.close()
                }
            }
            salawatPreviewPlayer = player
            player.setOnPreparedListener { ready ->
                if (salawatPreviewPlayer === ready) {
                    ready.start()
                } else {
                    try {
                        ready.release()
                    } catch (_: Exception) {}
                }
            }
            player.prepareAsync()
        } catch (_: Exception) {
            stopSalawatPreviewPlayer()
        }
    }

    @Suppress("DEPRECATION")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        hasLiveUiEngine = true
        qiblaSensorHandler = QiblaSensorHandler(this, flutterEngine.dartExecutor.binaryMessenger)

        val assetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "religious_tasks_app/asset_packs")
        assetPackChannel = assetChannel
        assetChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "readAssetBytes" -> {
                    val rawPath = call.argument<String>("path")
                    if (rawPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Missing asset path", null)
                        return@setMethodCallHandler
                    }
                    val cleanPath = rawPath.removePrefix("assets/")
                    assetExecutor.execute {
                        try {
                            val bytes = applicationContext.assets.open(cleanPath).use { it.readBytes() }
                            mainHandler.post { result.success(bytes) }
                        } catch (e: Exception) {
                            mainHandler.post { result.error("ASSET_NOT_FOUND", e.message, null) }
                        }
                    }
                }
                "readMushafPageBundle" -> {
                    val rawLayoutPath = call.argument<String>("layoutPath")
                    val rawFontPath = call.argument<String>("fontPath")
                    if (rawLayoutPath.isNullOrBlank() || rawFontPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Missing layoutPath or fontPath", null)
                        return@setMethodCallHandler
                    }
                    val cleanLayout = rawLayoutPath.removePrefix("assets/")
                    val cleanFont = rawFontPath.removePrefix("assets/")
                    assetExecutor.execute {
                        try {
                            val layoutBytes = applicationContext.assets.open(cleanLayout).use { it.readBytes() }
                            val fontBytes = applicationContext.assets.open(cleanFont).use { it.readBytes() }
                            mainHandler.post {
                                result.success(
                                    mapOf(
                                        "layout" to layoutBytes,
                                        "font" to fontBytes
                                    )
                                )
                            }
                        } catch (e: Exception) {
                            mainHandler.post { result.error("ASSET_NOT_FOUND", e.message, null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "religious_tasks_app/native_adhan")
        methodChannel = channel
        NativeOverlayController.onGardenOverlayVisibilityChanged = { active ->
            mainHandler.post {
                methodChannel?.invokeMethod("gardenOverlayStateChanged", active)
            }
        }
        NativeOverlayController.onGardenOverlayTapRecorded = {
            if (isActivityResumed) {
                mainHandler.post {
                    methodChannel?.invokeMethod("gardenOverlayTapped", null)
                }
            }
        }
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "hideNativeSplash" -> {
                        result.success(null)
                    }
                    "getInitialWidgetTarget" -> {
                        val target = pendingWidgetTarget
                        pendingWidgetTarget = null
                        result.success(target)
                    }
                    "getAndroidId" -> {
                        val androidId = Settings.Secure.getString(
                            contentResolver,
                            Settings.Secure.ANDROID_ID
                        )
                        result.success(androidId ?: "")
                    }
                    "getInstallReferrer" -> {
                        fetchInstallReferrer(result)
                    }
                    "getDeviceLabel" -> {
                        val manufacturer = (Build.MANUFACTURER ?: "").trim()
                        val model = (Build.MODEL ?: "").trim()
                        val prettyManufacturer = if (manufacturer.isNotEmpty()) {
                            manufacturer.replaceFirstChar { it.uppercase() }
                        } else {
                            ""
                        }
                        val label = if (prettyManufacturer.isNotEmpty() &&
                            model.isNotEmpty() &&
                            !model.lowercase().startsWith(manufacturer.lowercase())
                        ) {
                            "$prettyManufacturer $model"
                        } else if (model.isNotEmpty()) {
                            model
                        } else {
                            prettyManufacturer
                        }
                        result.success(label.trim())
                    }
                    "consumeWidgetTasbeehDelta" -> {
                        val prefs = getSharedPreferences(WIDGET_STATE_PREFS, Context.MODE_PRIVATE)
                        val delta = prefs.safeInt(DhikrWidgetProvider.KEY_PENDING_TASBEEH, 0)
                        val todayCount = prefs.safeInt(DhikrWidgetProvider.KEY_TODAY_TASBEEH, 0)
                        if (delta != 0) {
                            prefs.edit().putInt(DhikrWidgetProvider.KEY_PENDING_TASBEEH, 0).apply()
                        }
                        result.success(mapOf("delta" to delta, "todayCount" to todayCount))
                    }
                    "pickGoogleAccount" -> {
                        try {
                            val intent = AccountManager.newChooseAccountIntent(
                                null, null, arrayOf("com.google"), false, null, null, null, null
                            )
                            pendingAccountResult = result
                            this@MainActivity.startActivityForResult(intent, REQUEST_CODE_PICK_ACCOUNT)
                        } catch (e: Exception) {
                            result.error("ACCOUNT_PICK_FAILED", e.message, null)
                        }
                    }
                    "setVolumeStopSettings" -> {
                        val stopAdhan = call.argument<Boolean>("stopAdhanOnVolume")
                        val stopSalawat = call.argument<Boolean>("stopSalawatOnVolume")
                        AdhanPlaybackService.saveVolumeStopSettings(
                            this@MainActivity,
                            stopAdhan,
                            stopSalawat
                        )
                        result.success(null)
                    }
                    "schedule" -> {
                        val requestCode = call.argument<Int>("requestCode")
                        val prayerKey = call.argument<String>("prayerKey")
                        val prayerName = call.argument<String>("prayerName")
                        val timeMillis = call.argument<Long>("timeMillis")
                        val soundType = call.argument<Int>("soundType") ?: 0
                        val moazzenId = call.argument<String>("moazzenId") ?: "default"

                        if (requestCode == null || prayerKey == null || prayerName == null || timeMillis == null) {
                            result.error("INVALID_ARGS", "Missing native adhan schedule arguments", null)
                            return@setMethodCallHandler
                        }

                        NativeAdhanScheduler.schedule(this@MainActivity, requestCode, prayerKey, prayerName, timeMillis, soundType, moazzenId)
                        result.success(null)
                    }
                    "cancel" -> {
                        val requestCode = call.argument<Int>("requestCode")
                        if (requestCode == null) {
                            result.error("INVALID_ARGS", "Missing native adhan cancel requestCode", null)
                            return@setMethodCallHandler
                        }

                        NativeAdhanScheduler.cancel(this@MainActivity, requestCode)
                        result.success(null)
                    }
                    "scheduleSalawatChain" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val intervalMinutes = call.argument<Number>("intervalMinutes")?.toInt() ?: 15
                        val anchorMillis = call.argument<Number>("anchorMillis")?.toLong() ?: System.currentTimeMillis()
                        val quietEnabled = call.argument<Boolean>("quietEnabled") ?: false
                        val quietStartHour = call.argument<Number>("quietStartHour")?.toInt() ?: 23
                        val quietStartMinute = call.argument<Number>("quietStartMinute")?.toInt() ?: 0
                        val quietEndHour = call.argument<Number>("quietEndHour")?.toInt() ?: 5
                        val quietEndMinute = call.argument<Number>("quietEndMinute")?.toInt() ?: 0
                        val forceResetCycle = call.argument<Boolean>("forceResetCycle") ?: false

                        NativeAdhanScheduler.scheduleSalawatChain(
                            context = this@MainActivity,
                            enabled = enabled,
                            intervalMinutes = intervalMinutes,
                            anchorMillis = anchorMillis,
                            quietEnabled = quietEnabled,
                            quietStartHour = quietStartHour,
                            quietStartMinute = quietStartMinute,
                            quietEndHour = quietEndHour,
                            quietEndMinute = quietEndMinute,
                            forceResetCycle = forceResetCycle
                        )
                        result.success(null)
                    }
                    "cancelSalawatChain" -> {
                        NativeAdhanScheduler.cancelSalawatChain(this@MainActivity)
                        result.success(null)
                    }
                    "scheduleFloatingDhikrChain" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val intervalMinutes = call.argument<Number>("intervalMinutes")?.toInt() ?: 15
                        val anchorMillis = call.argument<Number>("anchorMillis")?.toLong() ?: System.currentTimeMillis()
                        val quietEnabled = call.argument<Boolean>("quietEnabled") ?: false
                        val quietStartHour = call.argument<Number>("quietStartHour")?.toInt() ?: 23
                        val quietStartMinute = call.argument<Number>("quietStartMinute")?.toInt() ?: 0
                        val quietEndHour = call.argument<Number>("quietEndHour")?.toInt() ?: 5
                        val quietEndMinute = call.argument<Number>("quietEndMinute")?.toInt() ?: 0
                        val forceResetCycle = call.argument<Boolean>("forceResetCycle") ?: false

                        NativeAdhanScheduler.scheduleFloatingDhikrChain(
                            context = this@MainActivity,
                            enabled = enabled,
                            intervalMinutes = intervalMinutes,
                            anchorMillis = anchorMillis,
                            quietEnabled = quietEnabled,
                            quietStartHour = quietStartHour,
                            quietStartMinute = quietStartMinute,
                            quietEndHour = quietEndHour,
                            quietEndMinute = quietEndMinute,
                            forceResetCycle = forceResetCycle
                        )
                        result.success(null)
                    }
                    "cancelFloatingDhikrChain" -> {
                        NativeAdhanScheduler.cancelFloatingDhikrChain(this@MainActivity)
                        result.success(null)
                    }
                    "stopPlayback" -> {
                        if (AdhanPlaybackService.isAdhanActive || AdhanPlaybackService.isSalawatActive) {
                            try {
                                val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                                    action = AdhanPlaybackService.ACTION_STOP_ADHAN
                                }
                                this@MainActivity.startService(intent)
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "playNow" -> {
                        val prayerKey = call.argument<String>("prayerKey") ?: "fajr"
                        val prayerName = call.argument<String>("prayerName") ?: "الصلاة"
                        val soundType = call.argument<Int>("soundType") ?: 0
                        val moazzenId = call.argument<String>("moazzenId") ?: "default"

                        if (soundType == 0) {
                            AdhanPlaybackService.postAlertNotification(
                                context = this@MainActivity,
                                prayerKey = prayerKey,
                                prayerName = prayerName,
                                playSound = false
                            )
                            result.success(null)
                            return@setMethodCallHandler
                        }

                        val isOreoOrHigher = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                        val canStartFgs = !isOreoOrHigher ||
                            isActivityResumed ||
                            AdhanPlaybackService.isAdhanActive ||
                            AdhanPlaybackService.isSalawatActive
                        if (!canStartFgs && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            AdhanPlaybackService.postAlertNotification(
                                context = this@MainActivity,
                                prayerKey = prayerKey,
                                prayerName = prayerName,
                                playSound = true
                            )
                            result.success(null)
                            return@setMethodCallHandler
                        }

                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, prayerKey)
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
                            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, soundType)
                            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, moazzenId)
                            putExtra(AdhanPlaybackService.EXTRA_STARTED_IN_FOREGROUND, isOreoOrHigher)
                        }

                        try {
                            if (isOreoOrHigher) {
                                ContextCompat.startForegroundService(this@MainActivity, intent)
                            } else {
                                this@MainActivity.startService(intent)
                            }
                        } catch (_: Exception) {
                            AdhanPlaybackService.postAlertNotification(
                                context = this@MainActivity,
                                prayerKey = prayerKey,
                                prayerName = prayerName,
                                playSound = true
                            )
                        }
                        result.success(null)
                    }
                    "playSalawatNow" -> {
                        val isOreoOrHigher = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                        val canStartFgs = !isOreoOrHigher ||
                            isActivityResumed ||
                            AdhanPlaybackService.isAdhanActive ||
                            AdhanPlaybackService.isSalawatActive
                        if (!canStartFgs && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            AdhanPlaybackService.postAlertNotification(
                                context = this@MainActivity,
                                prayerKey = "salawat",
                                prayerName = "الصلاة على النبي",
                                playSound = true
                            )
                            result.success(null)
                            return@setMethodCallHandler
                        }

                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, "salawat")
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, "الصلاة على النبي")
                            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, 99)
                            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, "default")
                            putExtra(AdhanPlaybackService.EXTRA_STARTED_IN_FOREGROUND, isOreoOrHigher)
                        }

                        try {
                            if (isOreoOrHigher) {
                                ContextCompat.startForegroundService(this@MainActivity, intent)
                            } else {
                                this@MainActivity.startService(intent)
                            }
                        } catch (_: Exception) {
                            AdhanPlaybackService.postAlertNotification(
                                context = this@MainActivity,
                                prayerKey = "salawat",
                                prayerName = "الصلاة على النبي",
                                playSound = true
                            )
                        }
                        result.success(null)
                    }
                    "bringToForeground" -> {
                        val intent = Intent(this@MainActivity, MainActivity::class.java)
                        intent.flags = Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK
                        this@MainActivity.startActivity(intent)
                        result.success(null)
                    }
                    "playCommunityChime" -> {
                        result.success(playCommunityApprovedChime())
                    }
                    "getAdhanAudioDir" -> {
                        val dir = File(filesDir, "adhan_audio")
                        if (!dir.exists()) {
                            dir.mkdirs()
                        }
                        result.success(dir.absolutePath)
                    }
                    "getSalawatAudioDir" -> {
                        val dir = File(filesDir, "salawat_audio")
                        if (!dir.exists()) {
                            dir.mkdirs()
                        }
                        result.success(dir.absolutePath)
                    }
                    "setSelectedSalawatVoice" -> {
                        val voiceId = call.argument<String>("voiceId") ?: "default"
                        val filePath = call.argument<String>("filePath")
                        AdhanPlaybackService.saveSelectedSalawatVoice(
                            this@MainActivity,
                            voiceId,
                            filePath
                        )
                        result.success(null)
                    }
                    "previewSalawatVoice" -> {
                        val voiceId = call.argument<String>("voiceId") ?: "default"
                        val filePath = call.argument<String>("filePath")
                        startSalawatPreview(voiceId, filePath)
                        result.success(null)
                    }
                    "stopSalawatPreview" -> {
                        stopSalawatPreviewPlayer()
                        result.success(null)
                    }
                    "getFocusGuardPermissions" -> {
                        result.success(
                            mapOf(
                                "usageAccess" to AthkarFocusGuardService.hasUsageAccess(this@MainActivity),
                                "overlay" to NativeOverlayController.canDrawOverlays(this@MainActivity),
                            )
                        )
                    }
                    "openUsageAccessSettings" -> {
                        AthkarFocusGuardService.openUsageAccessSettings(this@MainActivity)
                        result.success(null)
                    }
                    "syncFocusGuardConfig" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val morningStartMinutes = call.argument<Int>("morningStartMinutes") ?: (6 * 60)
                        val eveningStartMinutes = call.argument<Int>("eveningStartMinutes") ?: (16 * 60)
                        val morningDoneToday = call.argument<Boolean>("morningDoneToday")
                        val eveningDoneToday = call.argument<Boolean>("eveningDoneToday")
                        AthkarFocusGuardService.saveConfig(
                            context = this@MainActivity,
                            enabled = enabled,
                            morningStartMinutes = morningStartMinutes,
                            eveningStartMinutes = eveningStartMinutes,
                            morningDoneToday = morningDoneToday,
                            eveningDoneToday = eveningDoneToday,
                        )
                        result.success(null)
                    }
                    "markFocusGuardAthkarDone" -> {
                        val isMorning = call.argument<Boolean>("isMorning") ?: true
                        AthkarFocusGuardService.markCompleted(this@MainActivity, isMorning)
                        result.success(null)
                    }
                    "scheduleAthkarAutoAlarms" -> {
                        val morningAt = call.argument<Number>("morningAtMillis")?.toLong()
                        val eveningAt = call.argument<Number>("eveningAtMillis")?.toLong()
                        val surahMulkAt = call.argument<Number>("surahMulkAtMillis")?.toLong()
                        if (morningAt != null && morningAt > 0L) {
                            NativeAdhanScheduler.scheduleAthkar(
                                this@MainActivity,
                                NativeAdhanScheduler.ATHKAR_MORNING_REQUEST_CODE,
                                AthkarAlarmReceiver.MODE_MORNING,
                                morningAt
                            )
                        } else {
                            NativeAdhanScheduler.cancelAthkar(
                                this@MainActivity,
                                NativeAdhanScheduler.ATHKAR_MORNING_REQUEST_CODE
                            )
                        }
                        if (eveningAt != null && eveningAt > 0L) {
                            NativeAdhanScheduler.scheduleAthkar(
                                this@MainActivity,
                                NativeAdhanScheduler.ATHKAR_EVENING_REQUEST_CODE,
                                AthkarAlarmReceiver.MODE_EVENING,
                                eveningAt
                            )
                        } else {
                            NativeAdhanScheduler.cancelAthkar(
                                this@MainActivity,
                                NativeAdhanScheduler.ATHKAR_EVENING_REQUEST_CODE
                            )
                        }
                        if (surahMulkAt != null && surahMulkAt > 0L) {
                            NativeAdhanScheduler.scheduleAthkar(
                                this@MainActivity,
                                NativeAdhanScheduler.SURAH_MULK_REQUEST_CODE,
                                AthkarAlarmReceiver.MODE_SURAH_MULK,
                                surahMulkAt
                            )
                        } else {
                            NativeAdhanScheduler.cancelAthkar(
                                this@MainActivity,
                                NativeAdhanScheduler.SURAH_MULK_REQUEST_CODE
                            )
                        }
                        result.success(null)
                    }
                    "cancelAllAthkarAutoAlarms" -> {
                        NativeAdhanScheduler.cancelAllLegacyAthkarBubbles(this@MainActivity)
                        result.success(null)
                    }
                    "setLockScreenPresentation" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setLockScreenPresentation(enabled)
                        result.success(null)
                    }
                    "canScheduleExactAlarms" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                            am.canScheduleExactAlarms()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }
                    "requestExactAlarmPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            try {
                                val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                                startActivity(intent)
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "setGardenAmbientSound" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        result.success(setGardenAmbientSound(enabled))
                    }
                    "hasOverlayPermission" -> {
                        result.success(NativeOverlayController.canDrawOverlays(this@MainActivity))
                    }
                    "requestOverlayPermission" -> {
                        NativeOverlayController.requestOverlayPermission(this@MainActivity)
                        result.success(null)
                    }
                    "showNativeOverlay" -> {
                        val mode = call.argument<String>("mode") ?: NativeOverlayController.MODE_DHIKR
                        val text = call.argument<String>("text")
                        val shown = when (mode) {
                            NativeOverlayController.MODE_RADIO ->
                                NativeOverlayController.showRadioOverlay(this@MainActivity)
                            NativeOverlayController.MODE_GARDEN ->
                                NativeOverlayController.showGardenBubble(this@MainActivity)
                            NativeOverlayController.MODE_MORNING,
                            NativeOverlayController.MODE_EVENING,
                            NativeOverlayController.MODE_SURAH_MULK ->
                                NativeOverlayController.showAthkarBubble(this@MainActivity, mode)
                            else ->
                                NativeOverlayController.showDhikrOverlay(this@MainActivity, text)
                        }
                        result.success(shown)
                    }
                    "showGardenOverlay" -> {
                        val raw = call.arguments as? Map<*, *>
                        val snapshot = raw?.entries?.associate { it.key.toString() to it.value }
                        val shown = NativeOverlayController.showGardenBubble(this@MainActivity, snapshot)
                        result.success(shown)
                    }
                    "syncGardenOverlaySnapshot" -> {
                        val raw = call.arguments as? Map<*, *>
                        val snapshot = raw?.entries?.associate { it.key.toString() to it.value }
                        if (snapshot != null) {
                            NativeOverlayController.syncGardenSnapshot(this@MainActivity, snapshot)
                        }
                        result.success(null)
                    }
                    "consumeGardenOverlayDelta" -> {
                        result.success(NativeOverlayController.consumeGardenDelta(this@MainActivity))
                    }
                    "closeNativeOverlay" -> {
                        val modeFilter = call.argument<String>("mode")
                        NativeOverlayController.closeOverlay(this@MainActivity, modeFilter)
                        result.success(null)
                    }
                    "isNativeOverlayActive" -> {
                        val modeFilter = call.argument<String>("mode")
                        result.success(NativeOverlayController.isActive(modeFilter))
                    }
                    "consumePendingNativeCrashes" -> {
                        result.success(NativeCrashRecorder.consumePending(applicationContext))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun playCommunityApprovedChime(): Boolean {
        return try {
            val descriptor = resources.openRawResourceFd(R.raw.community_approved)
                ?: return false
            communityChimePlayer?.let { prev ->
                try {
                    if (prev.isPlaying) prev.stop()
                    prev.release()
                } catch (_: Exception) {}
            }
            communityChimePlayer = null
            val player = MediaPlayer()
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            player.setAudioAttributes(attributes)
            player.setVolume(1.0f, 1.0f)
            player.setDataSource(
                descriptor.fileDescriptor,
                descriptor.startOffset,
                descriptor.length
            )
            descriptor.close()
            player.setOnCompletionListener { mp ->
                try {
                    mp.release()
                } catch (_: Exception) {}
                if (communityChimePlayer === mp) {
                    communityChimePlayer = null
                }
            }
            player.setOnErrorListener { mp, _, _ ->
                try {
                    mp.release()
                } catch (_: Exception) {}
                if (communityChimePlayer === mp) {
                    communityChimePlayer = null
                }
                true
            }
            player.prepare()
            player.start()
            communityChimePlayer = player
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopGardenAmbientTrack() {
        gardenFadeRunnable?.let { mainHandler.removeCallbacks(it) }
        gardenFadeRunnable = null
        gardenAmbientTrack?.let { track ->
            try {
                if (track.playState == AudioTrack.PLAYSTATE_PLAYING) {
                    track.pause()
                    track.flush()
                }
                track.release()
            } catch (_: Exception) {}
        }
        gardenAmbientTrack = null
    }

    private fun setGardenAmbientSound(enabled: Boolean): Boolean {
        stopGardenAmbientTrack()
        if (!enabled) {
            return true
        }
        return try {
            val wavBytes = resources.openRawResource(R.raw.garden_ambient).use { it.readBytes() }
            if (wavBytes.size <= 44) return false

            var offset = 12
            var sampleRate = 24000
            var dataOffset = 44
            var dataSize = wavBytes.size - 44

            while (offset + 8 <= wavBytes.size) {
                val id = String(wavBytes, offset, 4, Charsets.US_ASCII)
                val chunkSize = (wavBytes[offset + 4].toInt() and 0xFF) or
                    ((wavBytes[offset + 5].toInt() and 0xFF) shl 8) or
                    ((wavBytes[offset + 6].toInt() and 0xFF) shl 16) or
                    ((wavBytes[offset + 7].toInt() and 0xFF) shl 24)
                val payloadStart = offset + 8
                if (id == "fmt " && payloadStart + 8 <= wavBytes.size) {
                    sampleRate = (wavBytes[payloadStart + 4].toInt() and 0xFF) or
                        ((wavBytes[payloadStart + 5].toInt() and 0xFF) shl 8) or
                        ((wavBytes[payloadStart + 6].toInt() and 0xFF) shl 16) or
                        ((wavBytes[payloadStart + 7].toInt() and 0xFF) shl 24)
                } else if (id == "data") {
                    dataOffset = payloadStart
                    dataSize = minOf(chunkSize, wavBytes.size - payloadStart)
                    break
                }
                offset = payloadStart + chunkSize + (chunkSize and 1)
            }

            if (dataSize <= 0 || (dataSize % 2) != 0) {
                dataSize = dataSize - (dataSize % 2)
            }
            if (dataSize <= 0) return false

            val pcmBytes = wavBytes.copyOfRange(dataOffset, dataOffset + dataSize)
            val frameCount = pcmBytes.size / 2
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            val format = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .setSampleRate(sampleRate)
                .build()
            val track = AudioTrack.Builder()
                .setAudioAttributes(attributes)
                .setAudioFormat(format)
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(pcmBytes.size)
                .build()

            val written = track.write(pcmBytes, 0, pcmBytes.size)
            if (written <= 0) {
                track.release()
                return false
            }
            track.setLoopPoints(0, frameCount, -1)
            track.setVolume(0.0f)
            track.play()
            gardenAmbientTrack = track

            var step = 0
            val totalSteps = 10
            val targetVol = 0.45f
            val fadeTask = object : Runnable {
                override fun run() {
                    val active = gardenAmbientTrack ?: return
                    if (active !== track) return
                    step++
                    val vol = (targetVol * step) / totalSteps
                    try {
                        active.setVolume(vol)
                    } catch (_: Exception) {
                        return
                    }
                    if (step < totalSteps) {
                        mainHandler.postDelayed(this, 50)
                    }
                }
            }
            gardenFadeRunnable = fadeTask
            mainHandler.postDelayed(fadeTask, 30)
            true
        } catch (_: Exception) {
            stopGardenAmbientTrack()
            false
        }
    }

    private fun isBackgroundAudioRunning(): Boolean {
        if (AdhanPlaybackService.isAdhanActive || AdhanPlaybackService.isSalawatActive) {
            return true
        }
        return try {
            val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager ?: return false
            @Suppress("DEPRECATION")
            am.getRunningServices(100).any {
                it.service.className == "com.ryanheise.audioservice.AudioService" && it.foreground
            }
        } catch (_: Exception) {
            false
        }
    }

    override fun shouldDestroyEngineWithHost(): Boolean {
        return !isChangingConfigurations && !isBackgroundAudioRunning()
    }

    override fun onDestroy() {
        val changingConfig = isChangingConfigurations
        val shouldCleanEngine = !changingConfig && !isBackgroundAudioRunning()
        if (!changingConfig) {
            hasLiveUiEngine = false
            if (activeUiActivityRef?.get() === this) {
                activeUiActivityRef = null
                NativeOverlayController.onGardenOverlayVisibilityChanged = null
                NativeOverlayController.onGardenOverlayTapRecorded = null
            }
        }
        communityChimePlayer?.let { player ->
            try {
                if (player.isPlaying) player.stop()
                player.release()
            } catch (_: Exception) {}
        }
        communityChimePlayer = null
        stopSalawatPreviewPlayer()
        stopGardenAmbientTrack()
        assetExecutor.shutdown()
        super.onDestroy()
        if (shouldCleanEngine) {
            try {
                FlutterEngineCache.getInstance().remove(AUDIO_SERVICE_ENGINE_ID)
            } catch (_: Exception) {}
        }
    }
}

package com.jimmy.religiousapp

import android.accounts.AccountManager
import android.app.Activity
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.view.WindowCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private var pendingAccountResult: MethodChannel.Result? = null
    private var qiblaSensorHandler: QiblaSensorHandler? = null
    private var methodChannel: MethodChannel? = null
    private var assetPackChannel: MethodChannel? = null
    private var pendingWidgetTarget: String? = null
    private var communityChimePlayer: MediaPlayer? = null
    private var gardenAmbientTrack: AudioTrack? = null
    private var gardenFadeRunnable: Runnable? = null
    private val assetExecutor = Executors.newFixedThreadPool(4)
    private val mainHandler = Handler(Looper.getMainLooper())

    companion object {
        private const val REQUEST_CODE_PICK_ACCOUNT = 1009
        private const val AUDIO_SERVICE_ENGINE_ID = "audio_service_engine"
        @Volatile
        private var hasLiveUiEngine = false
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.decorView.isForceDarkAllowed = false
        }
        extractWidgetTarget(intent)
        deliverPendingWidgetTarget()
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
        val cached = FlutterEngineCache.getInstance().get(AUDIO_SERVICE_ENGINE_ID)
        if (cached != null) {
            val engineHealthy = cached.dartExecutor.isExecutingDart
            val keepCached = engineHealthy && (hasLiveUiEngine || isBackgroundAudioRunning())
            if (!keepCached) {
                FlutterEngineCache.getInstance().remove(AUDIO_SERVICE_ENGINE_ID)
                try {
                    cached.destroy()
                } catch (_: Exception) {}
                hasLiveUiEngine = false
            }
        }
        return super.provideFlutterEngine(context)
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
                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, prayerKey)
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
                            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, soundType)
                            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, moazzenId)
                            putExtra(AdhanPlaybackService.EXTRA_STARTED_IN_FOREGROUND, isOreoOrHigher)
                        }

                        try {
                            if (isOreoOrHigher) {
                                this@MainActivity.startForegroundService(intent)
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
                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, "salawat")
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, "الصلاة على النبي")
                            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, 99)
                            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, "default")
                            putExtra(AdhanPlaybackService.EXTRA_STARTED_IN_FOREGROUND, isOreoOrHigher)
                        }

                        try {
                            if (isOreoOrHigher) {
                                this@MainActivity.startForegroundService(intent)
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
        }
        communityChimePlayer?.let { player ->
            try {
                if (player.isPlaying) player.stop()
                player.release()
            } catch (_: Exception) {}
        }
        communityChimePlayer = null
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

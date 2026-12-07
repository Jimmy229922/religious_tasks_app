package com.jimmy.religiousapp

import android.accounts.AccountManager
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var pendingAccountResult: MethodChannel.Result? = null
    private var qiblaSensorHandler: QiblaSensorHandler? = null
    private var methodChannel: MethodChannel? = null
    private var pendingWidgetTarget: String? = null
    private var nativeSplashOverlay: NativeSplashOverlay? = null

    companion object {
        private const val REQUEST_CODE_PICK_ACCOUNT = 1009
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.decorView.isForceDarkAllowed = false
        }
        extractWidgetTarget(intent)
        attachNativeSplash()
    }

    private fun attachNativeSplash() {
        val root = findViewById<FrameLayout>(android.R.id.content) ?: return
        val overlay = NativeSplashOverlay(this)
        nativeSplashOverlay = overlay
        WindowCompat.setDecorFitsSystemWindows(window, false)
        WindowInsetsControllerCompat(window, window.decorView).isAppearanceLightStatusBars =
            !overlay.isDarkTheme
        root.addView(
            overlay,
            ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
    }

    override fun onDestroy() {
        nativeSplashOverlay?.cancelAndDetach()
        nativeSplashOverlay = null
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val target = intent.getStringExtra("widget_target")
        if (!target.isNullOrBlank()) {
            pendingWidgetTarget = target
            methodChannel?.invokeMethod("openWidgetTarget", target)
        }
    }

    private fun extractWidgetTarget(intent: Intent?) {
        val target = intent?.getStringExtra("widget_target")
        if (!target.isNullOrBlank()) {
            pendingWidgetTarget = target
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            if (AdhanPlaybackService.shouldStopOnVolumeKey(this)) {
                val intent = Intent(this, AdhanPlaybackService::class.java).apply {
                    action = AdhanPlaybackService.ACTION_VOLUME_STOP
                }
                startService(intent)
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

    @Suppress("DEPRECATION")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        qiblaSensorHandler = QiblaSensorHandler(this, flutterEngine.dartExecutor.binaryMessenger)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "religious_tasks_app/native_adhan")
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "hideNativeSplash" -> {
                        nativeSplashOverlay?.requestDismiss()
                        nativeSplashOverlay = null
                        result.success(null)
                    }
                    "getInitialWidgetTarget" -> {
                        val target = pendingWidgetTarget
                        pendingWidgetTarget = null
                        result.success(target)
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
                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            action = AdhanPlaybackService.ACTION_STOP_ADHAN
                        }
                        this@MainActivity.startService(intent)
                        result.success(null)
                    }
                    "playNow" -> {
                        val prayerKey = call.argument<String>("prayerKey") ?: "fajr"
                        val prayerName = call.argument<String>("prayerName") ?: "الصلاة"
                        val soundType = call.argument<Int>("soundType") ?: 0
                        val moazzenId = call.argument<String>("moazzenId") ?: "default"

                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, prayerKey)
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
                            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, soundType)
                            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, moazzenId)
                        }

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            this@MainActivity.startForegroundService(intent)
                        } else {
                            this@MainActivity.startService(intent)
                        }
                        result.success(null)
                    }
                    "playSalawatNow" -> {
                        val intent = Intent(this@MainActivity, AdhanPlaybackService::class.java).apply {
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, "salawat")
                            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, "الصلاة على النبي")
                            putExtra(AdhanPlaybackService.EXTRA_SOUND_TYPE, 99)
                            putExtra(AdhanPlaybackService.EXTRA_MOAZZEN_ID, "default")
                        }

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            this@MainActivity.startForegroundService(intent)
                        } else {
                            this@MainActivity.startService(intent)
                        }
                        result.success(null)
                    }
                    "bringToForeground" -> {
                        val intent = Intent(this@MainActivity, MainActivity::class.java)
                        intent.flags = Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK
                        this@MainActivity.startActivity(intent)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

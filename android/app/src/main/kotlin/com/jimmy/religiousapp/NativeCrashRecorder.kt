package com.jimmy.religiousapp

import android.content.Context
import android.os.Build
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean

object NativeCrashRecorder {
    private const val PREFS_NAME = "native_crash_telemetry_v1"
    private const val KEY_QUEUE = "pending_events_json"
    private const val MAX_QUEUED_EVENTS = 15
    private const val MAX_STACK_CHARS = 4500
    private val installed = AtomicBoolean(false)

    fun install(context: Context) {
        if (!installed.compareAndSet(false, true)) return
        val appContext = context.applicationContext
        val previousHandler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            try {
                recordException(
                    context = appContext,
                    source = "AndroidUncaughtException",
                    severity = "fatal",
                    throwable = throwable,
                    threadName = thread.name,
                    commitSync = true
                )
            } catch (_: Throwable) {
            } finally {
                previousHandler?.uncaughtException(thread, throwable)
            }
        }
    }

    fun recordNonFatal(
        context: Context,
        source: String,
        throwable: Throwable,
        severity: String = "error"
    ) {
        try {
            recordException(
                context = context.applicationContext,
                source = source,
                severity = severity,
                throwable = throwable,
                threadName = Thread.currentThread().name,
                commitSync = false
            )
        } catch (_: Throwable) {
        }
    }

    fun consumePending(context: Context): List<Map<String, Any?>> {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_QUEUE, null)?.trim() ?: return emptyList()
        if (raw.isEmpty()) return emptyList()
        prefs.edit().remove(KEY_QUEUE).apply()

        return try {
            val arr = JSONArray(raw)
            val result = ArrayList<Map<String, Any?>>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                result.add(
                    mapOf(
                        "source" to obj.optString("source", "NativeAndroid"),
                        "severity" to obj.optString("severity", "fatal"),
                        "errorType" to obj.optString("errorType", "Throwable"),
                        "message" to obj.optString("message", ""),
                        "stackTrace" to obj.optString("stackTrace", ""),
                        "threadName" to obj.optString("threadName", ""),
                        "deviceModel" to obj.optString("deviceModel", ""),
                        "osVersion" to obj.optString("osVersion", ""),
                        "appVersion" to obj.optString("appVersion", ""),
                        "occurredAtMs" to obj.optLong("occurredAtMs", 0L)
                    )
                )
            }
            result
        } catch (_: Throwable) {
            emptyList()
        }
    }

    @Synchronized
    private fun recordException(
        context: Context,
        source: String,
        severity: String,
        throwable: Throwable,
        threadName: String,
        commitSync: Boolean
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existingRaw = prefs.getString(KEY_QUEUE, null)
        val queue = try {
            if (!existingRaw.isNullOrBlank()) JSONArray(existingRaw) else JSONArray()
        } catch (_: Throwable) {
            JSONArray()
        }

        val item = JSONObject().apply {
            put("source", source.take(80))
            put("severity", severity)
            put("errorType", throwable.javaClass.name.take(160))
            put("message", (throwable.message ?: throwable.toString()).take(800))
            put("stackTrace", Log.getStackTraceString(throwable).take(MAX_STACK_CHARS))
            put("threadName", threadName.take(80))
            put("deviceModel", resolveDeviceLabel())
            put("osVersion", "Android ${Build.VERSION.RELEASE ?: ""} (SDK ${Build.VERSION.SDK_INT})")
            put("appVersion", resolveAppVersion(context))
            put("occurredAtMs", System.currentTimeMillis())
        }
        queue.put(item)

        val trimmed = if (queue.length() > MAX_QUEUED_EVENTS) {
            val kept = JSONArray()
            val start = queue.length() - MAX_QUEUED_EVENTS
            for (i in start until queue.length()) {
                kept.put(queue.get(i))
            }
            kept
        } else {
            queue
        }

        val editor = prefs.edit().putString(KEY_QUEUE, trimmed.toString())
        if (commitSync) {
            editor.commit()
        } else {
            editor.apply()
        }
    }

    private fun resolveDeviceLabel(): String {
        val manufacturer = (Build.MANUFACTURER ?: "").trim()
        val model = (Build.MODEL ?: "").trim()
        val prettyManufacturer = manufacturer.replaceFirstChar { it.uppercase() }
        return if (
            prettyManufacturer.isNotEmpty() &&
            model.isNotEmpty() &&
            !model.lowercase().startsWith(manufacturer.lowercase())
        ) {
            "$prettyManufacturer $model"
        } else if (model.isNotEmpty()) {
            model
        } else {
            prettyManufacturer
        }.trim()
    }

    @Suppress("DEPRECATION")
    private fun resolveAppVersion(context: Context): String {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageInfo(
                    context.packageName,
                    android.content.pm.PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                context.packageManager.getPackageInfo(context.packageName, 0)
            }
            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                info.versionCode.toLong()
            }
            "${info.versionName ?: ""}+$code".trim('+')
        } catch (_: Throwable) {
            ""
        }
    }
}

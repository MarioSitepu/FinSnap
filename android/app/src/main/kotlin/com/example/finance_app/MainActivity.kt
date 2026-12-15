package com.example.finance_app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.Calendar
import java.util.concurrent.TimeUnit

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val METHOD_CHANNEL = "finsnap/intents"
        private const val EVENT_CHANNEL = "finsnap/intent_events"
        private const val MIDNIGHT_WORK_NAME = "finsnap_midnight_widget_refresh"
    }

    private var initialPayload: Map<String, String>? = null
    private var eventSink: EventChannel.EventSink? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialPayload = extractIntentPayload(intent)
        Log.i("FinSnapShare", "onCreate action=${intent?.action} payload=$initialPayload")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractIntentPayload(intent) ?: return
        initialPayload = payload
        Log.i("FinSnapShare", "onNewIntent action=${intent.action} payload=$payload sink=${eventSink != null}")
        runOnUiThread {
            if (eventSink != null) {
                eventSink?.success(payload)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialIntent" -> {
                        val payload = initialPayload
                        initialPayload = null
                        result.success(payload)
                    }
                    "scheduleMidnightWidgetRefresh" -> {
                        scheduleMidnightWidgetRefresh()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })
    }

    private fun scheduleMidnightWidgetRefresh() {
        val now = Calendar.getInstance()
        val target = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 5)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val initialDelayMs = (target.timeInMillis - now.timeInMillis).coerceAtLeast(60_000L)

        val workRequest = PeriodicWorkRequestBuilder<MidnightWidgetRefreshWorker>(
            24,
            TimeUnit.HOURS,
        ).setInitialDelay(initialDelayMs, TimeUnit.MILLISECONDS).build()

        WorkManager.getInstance(applicationContext).enqueueUniquePeriodicWork(
            MIDNIGHT_WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            workRequest,
        )
    }

    private fun extractIntentPayload(intent: Intent?): Map<String, String>? {
        if (intent == null) return null

        if (intent.action == Intent.ACTION_VIEW && intent.data != null) {
            return mapOf(
                "kind" to "deep_link",
                "uri" to intent.data.toString(),
            )
        }

        if (intent.action == Intent.ACTION_SEND || intent.action == Intent.ACTION_SEND_MULTIPLE) {
            val isImageType = intent.type == null ||
                intent.type?.startsWith("image/") == true ||
                intent.type == "*/*"
            if (!isImageType) return null

            val streamUri = extractSharedImageUri(intent)
            if (streamUri != null) {
                val cachedPath = copyUriToCache(streamUri) ?: return null
                return mapOf(
                    "kind" to "share_image",
                    "path" to cachedPath,
                )
            }
        }
        return null
    }

    private fun extractSharedImageUri(intent: Intent): Uri? {
        if (intent.action == Intent.ACTION_SEND) {
            val extraUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            if (extraUri != null) return extraUri
        } else if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            val extraList: ArrayList<Uri>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            }
            val first = extraList?.firstOrNull()
            if (first != null) return first
        }

        // Android 14–16 galleries & messaging apps frequently pass shared URIs via ClipData.
        val clip = intent.clipData
        if (clip != null && clip.itemCount > 0) {
            val clipUri = clip.getItemAt(0)?.uri
            if (clipUri != null) return clipUri
        }

        return intent.data
    }

    private fun copyUriToCache(uri: Uri): String? {
        return try {
            val input = contentResolver.openInputStream(uri) ?: return null
            val outFile = File(cacheDir, "shared_receipt_${System.currentTimeMillis()}.jpg")
            input.use { src ->
                FileOutputStream(outFile).use { dst ->
                    src.copyTo(dst)
                }
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}

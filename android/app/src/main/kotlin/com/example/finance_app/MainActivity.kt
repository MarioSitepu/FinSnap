package com.example.finance_app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "sakuai/intents"
        private const val EVENT_CHANNEL = "sakuai/intent_events"
    }

    private var initialPayload: Map<String, String>? = null
    private var eventSink: EventChannel.EventSink? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialPayload = extractIntentPayload(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractIntentPayload(intent) ?: return
        if (eventSink != null) {
            eventSink?.success(payload)
        } else {
            initialPayload = payload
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

    private fun extractIntentPayload(intent: Intent?): Map<String, String>? {
        if (intent == null) return null

        if (intent.action == Intent.ACTION_VIEW && intent.data != null) {
            return mapOf(
                "kind" to "deep_link",
                "uri" to intent.data.toString(),
            )
        }

        if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("image/") == true) {
            val streamUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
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

    private fun copyUriToCache(uri: Uri): String? {
        return try {
            val outFile = File(cacheDir, "shared_receipt_${System.currentTimeMillis()}.jpg")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}

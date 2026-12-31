package com.libreamp.kashou

import android.app.SearchManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val EQUALIZER_CHANNEL = "com.libreamp.kashou/equalizer"
    private val INTENT_CHANNEL = "com.libreamp.kashou/intent"
    private var pendingLink: String? = null
    private var intentChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingLink = linkOf(intent)
    }

    private fun linkOf(intent: Intent?): String? {
        if (intent?.action != MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH) return intent?.data?.toString()
        return "kashou://play?q=" + Uri.encode(intent.getStringExtra(SearchManager.QUERY) ?: "")
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        linkOf(intent)?.let {
            pendingLink = it
            intentChannel?.invokeMethod("link", it)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PlayerWidget.attach(flutterEngine, this)
        Waveform.attach(flutterEngine.dartExecutor.binaryMessenger)

        intentChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INTENT_CHANNEL)
        intentChannel?.setMethodCallHandler { call, result ->
            if (call.method == "consumeLink") {
                result.success(pendingLink)
                pendingLink = null
            } else if (call.method == "isTv") {
                val uiMode = (getSystemService(android.content.Context.UI_MODE_SERVICE) as? android.app.UiModeManager)?.currentModeType
                val hasLeanback = packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_LEANBACK)
                result.success(uiMode == android.content.res.Configuration.UI_MODE_TYPE_TELEVISION || hasLeanback)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EQUALIZER_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAllFilesAccess" -> {
                    result.success(android.os.Environment.isExternalStorageManager())
                }
                "openAllFilesSettings" -> {
                    val intent = android.content.Intent(
                        android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                        android.net.Uri.parse("package:$packageName")
                    )
                    startActivity(intent)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}

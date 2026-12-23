package com.whysound.why_sound

import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.whysound/cookies"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val cm = CookieManager.getInstance()
                when (call.method) {
                    "getCookies" -> {
                        cm.flush()
                        val url = call.argument<String>("url") ?: "https://music.youtube.com"
                        result.success(cm.getCookie(url) ?: "")
                    }
                    "clearCookies" -> {
                        cm.removeAllCookies {
                            cm.flush()
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

package com.paisapal.paisapal

import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity, as local_auth (app lock) needs.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paisapal/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "info" -> result.success(
                        mapOf(
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "manufacturer" to PlatformSettings.manufacturer(),
                            "hasAutoStartScreen" to PlatformSettings.hasAutoStartScreen(),
                            "debuggable" to PlatformSettings.isDebuggable(this),
                        ),
                    )
                    "getAcceptPhoneSenders" ->
                        result.success(PlatformSettings.acceptPhoneSenders(this))
                    "setAcceptPhoneSenders" -> {
                        PlatformSettings.setAcceptPhoneSenders(this, call.arguments == true)
                        result.success(null)
                    }
                    "openAutoStartSettings" ->
                        result.success(PlatformSettings.openAutoStart(this))
                    "openAppSettings" -> {
                        PlatformSettings.openAppDetails(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

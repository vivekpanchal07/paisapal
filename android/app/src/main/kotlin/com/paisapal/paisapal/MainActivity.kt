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
                    "smsAccess" -> result.success(
                        mapOf(
                            "receive" to SmsInbox.canReceive(this),
                            "read" to SmsInbox.canRead(this),
                        ),
                    )
                    "getLastSmsCheck" -> result.success(SmsInbox.lastCheck(this))
                    "setLastSmsCheck" -> {
                        SmsInbox.setLastCheck(this, (call.arguments as Number).toLong())
                        result.success(null)
                    }
                    "readSms" -> SmsInbox.read(
                        applicationContext,
                        from = call.argument<Number>("from")!!.toLong(),
                        until = call.argument<Number>("until")!!.toLong(),
                        result = result,
                    )
                    "startNotificationTest" -> {
                        NotificationTest.turnOn(this)
                        result.success(null)
                    }
                    "notificationAccess" -> result.success(PaymentNotifications.hasAccess(this))
                    "openNotificationAccess" -> {
                        PaymentNotifications.openAccess(this)
                        result.success(null)
                    }
                    "chosenApps" -> result.success(PaymentNotifications.chosen(this))
                    "chooseApps" -> {
                        PaymentNotifications.choose(this, call.arguments<List<String>>().orEmpty())
                        result.success(null)
                    }
                    "installedApps" -> result.success(
                        PaymentNotifications.installed(this, call.arguments<List<String>>().orEmpty()),
                    )
                    "testNotifications" -> result.success(NotificationTest.list(this))
                    "clearTestNotifications" -> {
                        NotificationTest.clear(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

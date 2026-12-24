package com.paisapal.paisapal

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Starts Dart without any screen, gives it the messages, and waits for it to
 * say it is done. Android allows a receiver about 10 seconds, so after 8 we
 * show a plain notification instead and stop.
 */
object SmsDartRunner {
    private const val CHANNEL = "paisapal/sms_background"
    private const val TIMEOUT_MS = 8_000L

    fun run(context: Context, messages: List<Map<String, Any>>, onFinished: () -> Unit) {
        val main = Handler(Looper.getMainLooper())
        val loader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) loader.startInitialization(context)

        loader.ensureInitializationCompleteAsync(context, null, main) {
            val engine = FlutterEngine(context)
            var finished = false

            fun finish(timedOut: Boolean) {
                if (finished) return
                finished = true
                if (timedOut) FallbackNotification.show(context)
                engine.destroy()
                onFinished()
            }

            val timeout = Runnable { finish(timedOut = true) }
            main.postDelayed(timeout, TIMEOUT_MS)

            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
                .setMethodCallHandler { call, result ->
                    when (call.method) {
                        "takeMessages" -> result.success(messages)
                        "done" -> {
                            result.success(null)
                            main.removeCallbacks(timeout)
                            // Let the reply reach Dart before the engine goes.
                            main.post { finish(timedOut = false) }
                        }
                        else -> result.notImplemented()
                    }
                }

            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:paisapal/platform/sms_background.dart",
                    "smsReceivedMain",
                ),
            )
        }
    }
}

package com.lifeos.lifeos

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The lock-screen ring screen. It runs its own Dart entry point (alarmMain)
 * that shows only the alarm and its challenge, above the lock screen, with
 * the screen kept on. Back does nothing while the alarm rings.
 */
class AlarmActivity : FlutterActivity() {
    companion object {
        @Volatile
        var instance: AlarmActivity? = null
    }

    override fun getDartEntrypointFunctionName(): String = "alarmMain"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        instance = this
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifeos/alarm_ring")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "current" -> result.success(AlarmService.current?.toString())
                    "stop" -> {
                        result.success(null)
                        val service = AlarmService.instance
                        if (service != null) service.stopRinging() else finishAndRemoveTask()
                    }
                    "close" -> {
                        result.success(null)
                        finishAndRemoveTask()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Back is blocked while the alarm rings.")
    override fun onBackPressed() {
        if (AlarmService.current == null) {
            @Suppress("DEPRECATION")
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }
}

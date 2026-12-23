package com.lifeos.lifeos

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifeos/alarms")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setAll" -> {
                        try {
                            AlarmStore.setAll(this, JSONArray(call.arguments as String))
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("alarm_schedule", error.message, null)
                        }
                    }
                    "active" -> result.success(AlarmService.current?.toString())
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        // Opening LifeOS while an alarm rings brings back its ring screen.
        if (AlarmService.current != null) {
            startActivity(AlarmService.ringIntent(this))
        }
    }
}
